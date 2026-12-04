// DataPrep Studio — Workspace (P5): TASK-P5-006 guided challenge lifecycle.
//
// Start/Reset replace the flow as one undo step; loading imports the real
// fixture files; Check validates the *output table* only. The panel never
// auto-opens, auto-starts or auto-runs, and it never disables the workspace.

import Foundation
import Domain
import DataEngine
import Execution
import Challenges
import ExploreUI

@MainActor
public extension WorkspaceModel {

    // MARK: - Entry / panel

    func toggleChallengePanel() {
        if challenge.isOpen {
            closeChallengePanel()
        } else {
            openChallengePanel()
        }
    }

    func openChallengePanel() {
        guard !challenge.isOpen else { return }
        challenge.isOpen = true
        challenge.isCollapsed = false
        challengeOpenFocusRequest &+= 1
        if let active = challenge.activeChallenge {
            AccessibilityAnnouncer.announce("Challenge in progress: \(active.title).")
        } else {
            AccessibilityAnnouncer.announce("Guided challenges opened. 3 challenges available.")
        }
    }

    func closeChallengePanel() {
        guard challenge.isOpen else { return }
        challenge.isOpen = false
        challengeFocusRequest &+= 1
    }

    func toggleChallengeCollapsed() {
        challenge.isCollapsed.toggle()
    }

    /// `Change` returns to the picker without touching the flow.
    func showChallengePicker() {
        guard !challenge.isChecking, challenge.loadState != .loading else { return }
        challenge.activeChallengeID = nil
        challenge.loadState = .idle
        challenge.hintsShown = 0
        challenge.checkState = .notChecked
        challenge.report = nil
        challenge.previousReport = nil
        challenge.checkedEpoch = -1
        challenge.checkedNodeID = nil
        challenge.targetNodeID = nil
        challenge.targetDescription = nil
        challenge.lastError = nil
        AccessibilityAnnouncer.announce("Choose another challenge. Current challenge progress is cleared.")
    }

    // MARK: - Target resolution

    /// Selected non-input step, else the single terminal step with a completed
    /// result. Never reads operation kind/order beyond input-vs-step.
    var challengeTarget: ChallengeTargetInfo? {
        guard challenge.hasActiveChallenge else { return nil }

        if let selected = selection, let node = graph.node(selected) {
            if node.kind == .input {
                return ChallengeTargetInfo(
                    nodeID: node.id, title: node.title, rowCount: 0, columnCount: 0,
                    canCheck: false,
                    reason: "Select a step after the input. Inputs are not checked."
                )
            }
            guard let result = results[node.id] else {
                return ChallengeTargetInfo(
                    nodeID: node.id, title: node.title, rowCount: 0, columnCount: 0,
                    canCheck: false,
                    reason: "Run the step first, then check its result."
                )
            }
            if stale.contains(node.id) || statuses[node.id] == .stale {
                return ChallengeTargetInfo(
                    nodeID: node.id, title: node.title,
                    rowCount: result.rowCount, columnCount: result.columnCount,
                    canCheck: false, reason: "This result is stale. Run to update it."
                )
            }
            if statuses[node.id] == .failed {
                return ChallengeTargetInfo(
                    nodeID: node.id, title: node.title,
                    rowCount: result.rowCount, columnCount: result.columnCount,
                    canCheck: false, reason: "This step failed. Fix the error, then run it."
                )
            }
            return ChallengeTargetInfo(
                nodeID: node.id, title: node.title,
                rowCount: result.rowCount, columnCount: result.columnCount,
                canCheck: true
            )
        }

        let terminals = graph.nodes.values.filter { node in
            node.kind != .input
                && !graph.edges.contains { $0.source == node.id }
        }
        let completed = terminals.filter { node in
            results[node.id] != nil && !stale.contains(node.id)
                && statuses[node.id] != .failed
        }
        if completed.count == 1, let node = completed.first {
            let result = results[node.id]
            return ChallengeTargetInfo(
                nodeID: node.id, title: node.title,
                rowCount: result?.rowCount ?? 0, columnCount: result?.columnCount ?? 0,
                canCheck: true
            )
        }
        if completed.count > 1 {
            return ChallengeTargetInfo(
                nodeID: UUID(), title: "", rowCount: 0, columnCount: 0,
                canCheck: false, reason: "Select the step whose output you want to check."
            )
        }
        return ChallengeTargetInfo(
            nodeID: UUID(), title: "", rowCount: 0, columnCount: 0,
            canCheck: false, reason: "Run the step first, then check its result."
        )
    }

    var challengeNeedsRecheck: Bool {
        challenge.report != nil && challenge.checkedEpoch != resultEpoch
    }

    // MARK: - Start / reset / next

    func startChallenge(_ id: String) async {
        guard let definition = ChallengeCatalog.challenge(id: id) else { return }
        guard runPhase != .running else { return }
        cancelChallengeCheck()
        challengeCheckGeneration &+= 1
        let generation = challengeCheckGeneration

        challenge.activeChallengeID = id
        challenge.isOpen = true
        challenge.isCollapsed = false
        challenge.loadState = .loading
        challenge.hintsShown = 0
        challenge.checkState = .notChecked
        challenge.report = nil
        challenge.previousReport = nil
        challenge.checkedEpoch = -1
        challenge.checkedNodeID = nil
        challenge.targetNodeID = nil
        challenge.targetDescription = nil
        challenge.lastError = nil

        let firstFile = definition.datasets.first?.fileName ?? "the dataset"
        AccessibilityAnnouncer.announce(
            "Starting challenge \(definition.title). Loading \(firstFile)."
        )

        do {
            let directory = try challengeFixtureDirectory(for: definition)
            let urls = try ChallengeFixtures.write(definition, to: directory)
            var inputs: [(imported: ImportResult, dataset: ChallengeDataset, url: URL)] = []
            for dataset in definition.datasets {
                guard let url = urls[dataset.fileName] else {
                    throw ChallengeError.missingFixture(dataset.fileName)
                }
                let imported = try await dataEngine.importCSV(url: url, config: dataset.config)
                inputs.append((imported.result, dataset, url))
            }
            guard generation == challengeCheckGeneration else { return }
            guard await replaceFlowForChallenge(inputs) != nil else {
                throw ChallengeError.flowNotReplaced
            }
            challenge.loadState = .ready
            challenge.checkState = .notChecked
            let rows = inputs.first?.imported.rowCount ?? 0
            AccessibilityAnnouncer.announce("Challenge ready. \(rows.formatted()) rows loaded.")
        } catch {
            guard generation == challengeCheckGeneration else { return }
            challenge.loadState = .failed(error.localizedDescription)
            challenge.lastError = error.localizedDescription
            AccessibilityAnnouncer.announceAssertive("Couldn't load the starting dataset.")
        }
    }

    /// Cancel while the starting dataset is still loading. No flow has been
    /// replaced yet, so the panel returns to the picker (GC-03).
    func cancelChallengeLoad() {
        guard challenge.loadState == .loading else { return }
        challengeCheckGeneration &+= 1
        challenge.activeChallengeID = nil
        challenge.loadState = .idle
        challenge.hintsShown = 0
        challenge.checkState = .notChecked
        challenge.report = nil
        challenge.previousReport = nil
        challenge.lastError = nil
        AccessibilityAnnouncer.announce("Challenge loading cancelled.")
    }

    func resetActiveChallenge() async {
        guard let id = challenge.activeChallengeID, !challenge.isChecking else { return }
        await startChallenge(id)
        if challenge.loadState == .ready {
            AccessibilityAnnouncer.announce("Challenge reset. The starting dataset is loaded.")
        }
    }

    func nextChallenge() async {
        guard let current = challenge.activeChallenge,
              let index = ChallengeCatalog.all.firstIndex(where: { $0.id == current.id }),
              ChallengeCatalog.all.indices.contains(index + 1),
              !challenge.isChecking
        else { return }
        await startChallenge(ChallengeCatalog.all[index + 1].id)
    }

    func finishActiveChallenge() {
        guard !challenge.isChecking else { return }
        closeChallengePanel()
        challenge.activeChallengeID = nil
        challenge.hintsShown = 0
        challenge.checkState = .notChecked
        challenge.report = nil
        challenge.previousReport = nil
        challenge.checkedEpoch = -1
        challenge.checkedNodeID = nil
        challenge.loadState = .idle
        AccessibilityAnnouncer.announce("Challenge finished. Your flow is unchanged.")
    }

    // MARK: - Hints

    func showNextChallengeHint() {
        guard let definition = challenge.activeChallenge else { return }
        guard challenge.hintsShown < definition.hints.count else { return }
        challenge.hintsShown += 1
        let index = challenge.hintsShown - 1
        AccessibilityAnnouncer.announce(
            "Hint \(challenge.hintsShown) of \(definition.hints.count). \(definition.hints[index])"
        )
    }

    // MARK: - Check

    func checkChallengeResult() {
        guard let definition = challenge.activeChallenge,
              challenge.loadState == .ready,
              !challenge.isChecking,
              let target = challengeTarget,
              target.canCheck
        else { return }
        guard let result = results[target.nodeID] else { return }

        challengeCheckGeneration &+= 1
        let generation = challengeCheckGeneration
        let epoch = resultEpoch
        challenge.checkState = .checking
        challenge.checkedEpoch = epoch
        challenge.checkedNodeID = target.nodeID
        challenge.targetNodeID = target.nodeID
        challenge.targetDescription =
            "Checking: \(target.title) · \(target.rowCount.formatted()) × \(target.columnCount)"
        challenge.lastError = nil
        AccessibilityAnnouncer.announce("Checking your result.")

        challengeCheckTask?.cancel()
        challengeCheckTask = Task { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await self.execution.snapshot(for: result)
                if Task.isCancelled || generation != self.challengeCheckGeneration {
                    return
                }
                let report = await Task.detached(priority: .userInitiated) {
                    ChallengeValidator.validate(snapshot: snapshot, challenge: definition)
                }.value
                if Task.isCancelled || generation != self.challengeCheckGeneration {
                    return
                }
                self.publishChallengeReport(report, checkedEpoch: epoch,
                                            nodeID: target.nodeID)
            } catch {
                if Task.isCancelled || generation != self.challengeCheckGeneration {
                    return
                }
                self.challenge.checkState = .notChecked
                self.challenge.report = nil
                self.challenge.lastError = "Could not check this result."
                AccessibilityAnnouncer.announce("Could not check this result.")
            }
        }
    }

    func cancelChallengeCheck() {
        guard challenge.isChecking else { return }
        challengeCheckGeneration &+= 1
        challengeCheckTask?.cancel()
        challengeCheckTask = nil
        challenge.previousReport = challenge.report
        challenge.report = nil
        challenge.checkState = .cancelled
        AccessibilityAnnouncer.announce("Check cancelled. Your flow was unchanged.")
    }

    private func publishChallengeReport(_ report: ChallengeValidationReport,
                                       checkedEpoch: Int,
                                       nodeID: NodeID) {
        // Epoch moved while the check ran (apply/run/upstream edit): never show
        // a stale pass/fail.
        guard checkedEpoch == resultEpoch else {
            challenge.report = nil
            challenge.checkState = .resultChanged
            challenge.lastError = nil
            AccessibilityAnnouncer.announce("Result changed during the check. Check again.")
            return
        }
        challenge.previousReport = nil
        challenge.report = report
        challenge.checkedEpoch = checkedEpoch
        challenge.checkedNodeID = nodeID
        challenge.checkState = report.allPassed ? .passed : .notYet
        if report.allPassed {
            AccessibilityAnnouncer.announce(
                "Challenge passed. \(report.passedCount) of \(report.totalCount) checks passed."
            )
        } else {
            let failed = report.totalCount - report.passedCount
            AccessibilityAnnouncer.announce(
                "\(failed) of \(report.totalCount) checks not met. Your flow is unchanged."
            )
        }
    }

    // MARK: - Fixtures

    private func challengeFixtureDirectory(for challenge: GuidedChallenge) throws -> URL {
        let fileManager = FileManager.default
        var bases: [URL] = []
        if let support = try? fileManager.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        ) {
            bases.append(support.appendingPathComponent("DataPrepStudio", isDirectory: true))
        }
        // Sandboxed/headless environments may deny Application Support; probe
        // with a real file so an existing-but-read-only directory is detected
        // (the previous code only checked directory creation).
        bases.append(fileManager.temporaryDirectory
            .appendingPathComponent("DataPrepStudio", isDirectory: true))

        for base in bases {
            let directory = base
                .appendingPathComponent("Challenges", isDirectory: true)
                .appendingPathComponent(challenge.id, isDirectory: true)
            do {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
                let probe = directory.appendingPathComponent(".write-probe")
                try Data("probe".utf8).write(to: probe, options: .atomic)
                try? fileManager.removeItem(at: probe)
                return directory
            } catch {
                continue
            }
        }
        throw ChallengeError.fixtureDirectoryUnavailable
    }

    private enum ChallengeError: LocalizedError {
        case missingFixture(String)
        case flowNotReplaced
        case fixtureDirectoryUnavailable

        var errorDescription: String? {
            switch self {
            case .missingFixture(let name):
                return "Fixture \(name) is missing."
            case .flowNotReplaced:
                return "The current flow could not be replaced."
            case .fixtureDirectoryUnavailable:
                return "No writable folder is available for challenge fixtures."
            }
        }
    }
}
