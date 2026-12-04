// DataPrep Studio — native accessibility audit (TASK-P4-005).
//
// Usage: swift run DataPrepApp --a11y-audit [--output <dir>]
//
// Builds the REAL Workspace view in an NSWindow and reads the native
// accessibility tree through the ApplicationServices AX API from the same
// process. This is the exact role/label/value/identifier data VoiceOver
// consumes (unlike a SwiftUI-only label unit test), so it closes the F-21 /
// P3 "native evidence deferred" residual without recording audio in a headless
// session. It also captures the focused element (key-window focus evidence).
//
// Exit code is non-zero when a required P4 control is missing from the tree or
// has an empty accessible name.

import Foundation
import SwiftUI
import AppKit
import ApplicationServices
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI

public enum WorkspaceAccessibilityAudit {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = WorkspaceAccessibilityAuditDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceAccessibilityAuditDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                let passed = try await WorkspaceAccessibilityAuditJob().run()
                exit(passed ? 0 : 1)
            } catch {
                FileHandle.standardError.write(Data("a11y audit failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

// MARK: - AX model

struct AXNode: Codable {
    let depth: Int
    let role: String
    let subrole: String
    let title: String
    let description: String
    let value: String
    let identifier: String
    let help: String
    let focused: Bool
}

@MainActor
private final class WorkspaceAccessibilityAuditJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var window: NSWindow?

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-4/a11y-evidence", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-a11y-fixtures",
                                    isDirectory: true)
    }

    func run() async throws -> Bool {
        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 400)
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 200)
        let recovery = RecoveryStore(directory: workingDirectory
            .appendingPathComponent("Recovery", isDirectory: true))
        let model = WorkspaceModel(dataEngine: engine, recoveryStore: recovery)

        let orders = try await engine.importCSV(url: fixtures.orders,
                                                config: SnapshotFixture.ordersConfig)
        guard let input = await model.addInput(result: orders.result, name: "orders.csv",
                                               url: fixtures.orders) else {
            throw AuditError.noNode
        }
        // P5 join kinds (TASK-P5-007): a second real source for the join pass.
        let customers = try await engine.importCSV(url: fixtures.customers,
                                                   config: SnapshotFixture.customersConfig)
        guard let customersNode = await model.addInput(result: customers.result,
                                                       name: "customers.csv",
                                                       url: fixtures.customers) else {
            throw AuditError.noNode
        }
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else { throw AuditError.noNode }
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = "paid"
        }
        model.applyDraft()

        // P5 reshape slice (TASK-P5-005): both inspectors are hosted in the
        // audit so their controls are verified in the native AX tree, not only
        // in unit tests.
        guard let aggregate = model.addStep(kind: .aggregate) else { throw AuditError.noNode }
        model.updateDraft { draft in
            // `discount` has NULL keys in the fixture: the real aggregate run
            // produces `aggregate.nullGroupKeys`, which feeds the P5 hint slot.
            draft.groupBy = ["discount"]
            draft.measures = [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]
        }
        model.applyDraft()
        guard let unpivot = model.addStep(kind: .unpivot) else { throw AuditError.noNode }
        model.updateDraft { draft in
            draft.selectedColumns = ["sum_total"]
            draft.unpivotColumnOrder = ["sum_total"]
            draft.nameColumn = "metric"
            draft.valueColumn = "value"
        }
        model.applyDraft()

        // P5 join kinds: a right join on the two real sources, so the segmented
        // selector and 8-row diagnostics are in the native tree.
        model.selectNode(input)
        guard let join = model.addStep(kind: .join) else { throw AuditError.noNode }
        _ = model.connect(source: customersNode, target: join)
        model.updateDraft { draft in
            draft.joinKind = .right
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()

        model.run()
        var ticks = 0
        while model.runPhase == .running, ticks < 400 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            ticks += 1
        }
        // A second edit makes Undo enabled; the dirty state exercises the save
        // status + autosave banner labels.
        model.selectNode(filter)
        model.updateDraft { draft in draft.value = "pending" }
        model.applyDraft()

        // Exercise the P4 recovery banner (G4-09 coverage) with a real recovery
        // package built from the current graph/sources.
        let built = WorkspaceProjectIO.makeSnapshot(
            projectID: model.projectID,
            name: model.projectName,
            createdAt: model.projectCreatedAt,
            graph: model.graph,
            sources: model.sources,
            references: model.sourceReferences
        )
        do {
            try recovery.write(built.snapshot, originalURL: nil)
            print("a11y-audit: recovery package written for banner coverage")
        } catch {
            print("a11y-audit: recovery write failed: \(error)")
        }
        model.checkForRecovery()

        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 120, y: 120),
                                size: DesignTokens.Control.designWindow),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "DataPrep Studio — Accessibility Audit"
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)

        let requiredCommon: [String: String] = [
            WX.root: "workspace root",
            WX.toolbar: "toolbar",
            WX.projectMenu: "project menu",
            WX.projectTitle: "project title",
            WX.saveStatus: "save status",
            WX.addData: "Add Data",
            WX.addStep: "Add Step",
            WX.run: "Run",
            WX.export: "Export",
            WX.undo: "Undo",
            WX.redo: "Redo",
            WX.sidebar: "sidebar",
            WX.inspector: "inspector",
            WX.outlineRow(input): "outline input row",
            WX.outlineRow(filter): "outline filter row",
            WX.outlineRow(aggregate): "outline aggregate row",
            WX.outlineRow(unpivot): "outline unpivot row",
            WX.node(input): "canvas input node",
            WX.node(filter): "canvas filter node",
            WX.node(aggregate): "canvas aggregate node",
            WX.node(unpivot): "canvas unpivot node",
            WX.recoverAction: "Recover action",
            WX.discardRecoveryAction: "Discard recovery action",
            WX.recoveryBanner: "recovery banner",
            // P5 learning layer (TASK-P5-004): toolbar toggle and header Learn
            // exist for every selection, so they are required in every pass.
            WX.learnerMode: "Learner Mode toggle",
            WX.learn: "Learn button",
        ]
        // Controls that only exist while the matching inspector is hosted.
        let aggregateRequired: [String: String] = [
            WX.aggregateGroupList: "Group by container",
            WX.aggregateAddColumn: "Add group column",
            WX.aggregateAddMeasure: "Add measure",
            WX.aggregateOutput: "Output columns container",
            WX.aggregateNullSemantics: "NULL semantics disclosure",
            WX.aggregateMeasureFunction(0): "measure function picker",
            WX.aggregateMeasureColumn(1): "measure column picker",
            WX.aggregateMeasureRemove(1): "measure remove",
        ]
        let unpivotRequired: [String: String] = [
            WX.unpivotSearch: "Unpivot search",
            WX.unpivotSelectAll: "Unpivot select all",
            WX.unpivotClear: "Unpivot clear",
            WX.unpivotColumnList: "Unpivot column list",
            WX.unpivotColumnRow("sum_total"): "Unpivot column row",
            WX.unpivotName: "Unpivot name column",
            WX.unpivotValue: "Unpivot value column",
            WX.unpivotValueType: "Unpivot value type",
            WX.unpivotOutput: "Unpivot output count",
        ]

        let joinRequired: [String: String] = [
            WX.joinKind: "join kind selector",
        ]

        let learningRequired: [String: String] = [
            WX.learningCard: "concept card container",
            WX.learningCardToggle: "concept card disclosure",
            WX.learningCardDismiss: "concept card Dismiss",
            WX.learningLearnMore: "Learn more",
            WX.qualityHint: "quality hint container",
            WX.qualityHintDetails: "hint Show details",
            WX.qualityHintDismiss: "hint Dismiss",
        ]
        let learningDismissedRequired: [String: String] = [
            WX.hintsChip: "Hints (1) chip",
            WX.learningCard: "concept card container",
        ]

        typealias Phase = (name: String, selection: NodeID,
                           required: [String: String],
                           prepare: (WorkspaceModel) -> Void)
        let phases: [Phase] = [
            ("Join types", join, joinRequired, { _ in }),
            ("Aggregate", aggregate, aggregateRequired, { _ in }),
            ("Unpivot", unpivot, unpivotRequired, { _ in }),
            ("Learning", aggregate, learningRequired, { model in
                model.setLearnerModeEnabled(true)
                model.learnAboutSelectedNode()
                model.inspectorTab = .config
            }),
            ("Learning hint dismissed", aggregate, learningDismissedRequired, { model in
                model.setLearnerModeEnabled(true)
                model.dismissQualityHint()
            }),
        ]

        let appElement = AXUIElementCreateApplication(getpid())
        var allNodes: [AXNode] = []
        var failures: [String] = []
        var coverage: [String] = []
        var focusedIdentifier = ""
        var focusedRole = ""
        var focusedWindow = ""

        for phase in phases {
            model.selectNode(phase.selection)
            model.inspectorTab = .config
            phase.prepare(model)
            let host = NSHostingView(rootView: WorkspaceRootView(model: model)
                .frame(width: DesignTokens.Control.designWindow.width,
                       height: DesignTokens.Control.designWindow.height))
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if let button = firstButton(in: host) {
                window.makeFirstResponder(button)
                try? await Task.sleep(nanoseconds: 300_000_000)
            }

            let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
            guard let axWindow = windows.first else { throw AuditError.noWindow }
            var phaseNodes: [AXNode] = []
            collect(axWindow, depth: 0, into: &phaseNodes)
            allNodes.append(contentsOf: phaseNodes)

            let required = requiredCommon.merging(phase.required) { first, _ in first }
            failures.append(contentsOf: verify(nodes: phaseNodes, required: required))

            focusedIdentifier = element(appElement, kAXFocusedUIElementAttribute)
                .map { string($0, kAXIdentifierAttribute) } ?? ""
            focusedRole = element(appElement, kAXFocusedUIElementAttribute)
                .map { string($0, kAXRoleAttribute) } ?? ""
            focusedWindow = element(appElement, kAXFocusedWindowAttribute)
                .map { string($0, kAXTitleAttribute) } ?? ""
            coverage.append("\(phase.name) pass — \(phaseNodes.count) AX nodes, "
                            + "\(phase.required.count) controls required")
            print("a11y-audit: \(phase.name) pass \(phaseNodes.count) AX nodes")
        }

        // Learn-more sheet pass: host the real sheet content and verify the
        // Close control in the native tree. `LearningLearnMoreSheet` is the
        // exact view the workspace presents with `.sheet(item:)`.
        model.selectNode(aggregate)
        model.inspectorTab = .config
        model.setLearnerModeEnabled(true)
        if let card = model.selectedConceptCard {
            let sheetHost = NSHostingView(rootView: LearningLearnMoreSheet(card: card, onClose: {})
                .frame(width: DesignTokens.Control.designWindow.width,
                       height: DesignTokens.Control.designWindow.height))
            window.contentView = sheetHost
            sheetHost.layoutSubtreeIfNeeded()
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
            if let axWindow = windows.first {
                var sheetNodes: [AXNode] = []
                collect(axWindow, depth: 0, into: &sheetNodes)
                allNodes.append(contentsOf: sheetNodes)
                failures.append(contentsOf: verify(nodes: sheetNodes, required: [
                    WX.learnMoreSheet: "Learn more sheet",
                    WX.learnMoreClose: "Learn more Close",
                    "ws.learning.sheet.reference": "Learn more reference",
                ]))
                coverage.append("Learn-more sheet pass — \(sheetNodes.count) AX nodes, "
                                + "2 sheet controls required")
                print("a11y-audit: Learn more sheet pass \(sheetNodes.count) AX nodes")
            }
        }

        // Guided challenges pass (TASK-P5-006): start C2, build/run a left join,
        // check it, then read the real tray tree (passed state + check rows).
        await model.startChallenge("orders-customers")
        if case .failed(let reason) = model.challenge.loadState {
            print("a11y-audit: challenge load FAILED: \(reason)")
        }

        // Ready state: Check result exists (before any run). This state is
        // deliberately audited before the passed state, where the primary
        // action is Next/Finish instead.
        do {
            let host = NSHostingView(rootView: WorkspaceRootView(model: model)
                .frame(width: DesignTokens.Control.designWindow.width,
                       height: DesignTokens.Control.designWindow.height))
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
            if let axWindow = windows.first {
                var nodes: [AXNode] = []
                collect(axWindow, depth: 0, into: &nodes)
                allNodes.append(contentsOf: nodes)
                failures.append(contentsOf: verify(nodes: nodes, required: [
                    WX.challengePanel: "Guided challenges panel",
                    WX.challengeStatus: "Guided challenges status",
                    WX.challengeCheck: "Check result",
                    WX.challengeHints: "Hints button",
                    WX.challengeChange: "Change challenge",
                    WX.challengeReset: "Reset challenge",
                    WX.challengeCollapse: "Collapse panel",
                    WX.challengeClose: "Close panel",
                ]))
                coverage.append("Guided challenges ready pass — \(nodes.count) AX nodes")
                print("a11y-audit: Guided challenges ready pass \(nodes.count) AX nodes")
            }
        }

        if let ordersSource = model.sources.first(where: { $0.name == "orders_400.csv" })?.nodeID,
           let customersSource = model.sources.first(where: { $0.name == "customers.csv" })?.nodeID {
            model.selectNode(ordersSource)
            if let challengeJoin = model.addStep(kind: .join) {
                _ = model.connect(source: customersSource, target: challengeJoin)
                model.updateDraft { draft in
                    draft.joinKind = .left
                    draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                                  rightColumn: "customer_id")]
                }
                model.applyDraft()
                model.run()
                var ticks = 0
                while model.runPhase == .running, ticks < 400 {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    ticks += 1
                }
                model.selectNode(challengeJoin)
                model.checkChallengeResult()
                ticks = 0
                while model.challenge.checkState == .checking, ticks < 400 {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    ticks += 1
                }
                print("a11y-audit: challenge state \(model.challenge.checkState)")
            }
        }
        model.challenge.hintsShown = 1
        let challengeRequired: [String: String] = [
            WX.challengeEntry: "Guided challenges entry",
            WX.challengePanel: "Guided challenges panel",
            WX.challengeTitle: "Guided challenges title",
            WX.challengeStatus: "Guided challenges status",
            WX.challengeHints: "Hints button",
            WX.challengeChange: "Change challenge",
            WX.challengeReset: "Reset challenge",
            WX.challengeCollapse: "Collapse panel",
            WX.challengeClose: "Close panel",
            WX.challengeNext: "Next challenge",
            WX.challengeCheckAgain: "Check again",
            WX.challengeCheckRow("row-count"): "check row",
        ]
        do {
            let host = NSHostingView(rootView: WorkspaceRootView(model: model)
                .frame(width: DesignTokens.Control.designWindow.width,
                       height: DesignTokens.Control.designWindow.height))
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
            if let axWindow = windows.first {
                var nodes: [AXNode] = []
                collect(axWindow, depth: 0, into: &nodes)
                allNodes.append(contentsOf: nodes)
                failures.append(contentsOf: verify(nodes: nodes, required: challengeRequired))
                coverage.append("Guided challenges pass — \(nodes.count) AX nodes, "
                                + "\(challengeRequired.count) controls required")
                print("a11y-audit: Guided challenges pass \(nodes.count) AX nodes")
            }
        }

        // Every interactive AX element with an identifier must have some
        // spoken name (description/title/value).
        let interactiveRoles: Set<String> = ["AXButton", "AXMenuButton", "AXPopUpButton",
                                             "AXCheckBox", "AXRadioButton", "AXSlider",
                                             "AXTextField", "AXLink"]
        for node in allNodes where interactiveRoles.contains(node.role) && !node.identifier.isEmpty {
            let name = [node.description, node.title, node.value]
                .first { !$0.isEmpty } ?? ""
            if name.isEmpty { failures.append("interactive \(node.identifier) has no name") }
        }

        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(allNodes)
        try json.write(to: outputDirectory.appendingPathComponent("ax-tree.json"))

        var seenIdentifiers: Set<String> = []
        let identified = allNodes
            .filter { !$0.identifier.isEmpty }
            .filter { seenIdentifiers.insert($0.identifier).inserted }
        let report = markdown(nodes: allNodes, identified: identified,
                              focusedIdentifier: focusedIdentifier,
                              focusedRole: focusedRole,
                              focusedWindow: focusedWindow,
                              coverage: coverage,
                              failures: failures)
        try report.write(to: outputDirectory.appendingPathComponent("a11y-native-report.md"),
                         atomically: false, encoding: .utf8)

        print("a11y-audit: \(allNodes.count) AX nodes (all passes), \(identified.count) identified, focused=\(focusedIdentifier.isEmpty ? "(none)" : focusedIdentifier) role=\(focusedRole) window=\(focusedWindow)")
        if failures.isEmpty {
            print("a11y-audit: PASS — every required P4/P5 control is in the native tree with a spoken name")
            return true
        }
        for failure in failures { print("a11y-audit: FAIL — \(failure)") }
        return false
    }

    private func verify(nodes: [AXNode], required: [String: String]) -> [String] {
        var failures: [String] = []
        let byIdentifier = Dictionary(nodes.filter { !$0.identifier.isEmpty }
            .map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        for (identifier, label) in required.sorted(by: { $0.key < $1.key }) {
            guard let node = byIdentifier[identifier] else {
                failures.append("missing \(label) (\(identifier))")
                continue
            }
            // Buttons/menus need a spoken name; containers may be labelled by
            // their child text, which is verified by the tree dump.
            let name = [node.description, node.title, node.value]
                .first { !$0.isEmpty } ?? ""
            if name.isEmpty && ["AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox"]
                .contains(node.role) {
                failures.append("empty accessible name for \(label) (\(identifier))")
            }
        }
        return failures
    }

    private func firstButton(in view: NSView) -> NSButton? {
        if let button = view as? NSButton { return button }
        for subview in view.subviews {
            if let button = firstButton(in: subview) { return button }
        }
        return nil
    }

    private func markdown(nodes: [AXNode], identified: [AXNode],
                          focusedIdentifier: String, focusedRole: String,
                          focusedWindow: String,
                          coverage: [String],
                          failures: [String]) -> String {
        var lines: [String] = []
        lines.append("# Workspace — native accessibility evidence (TASK-P4-005 / TASK-P5-004 / TASK-P5-005)")
        lines.append("")
        lines.append("> Generated by `swift run DataPrepApp --a11y-audit` against the real")
        lines.append("> `WorkspaceRootView` hosted in an NSWindow. The rows below are read from the")
        lines.append("> ApplicationServices AX tree (`AXUIElementCreateApplication(getpid())`), i.e. the")
        lines.append("> role/label/value/help data VoiceOver consumes. No audio is recorded (headless")
        lines.append("> session); the spoken text is the `description`/`value` column.")
        lines.append("")
        lines.append("## Result")
        lines.append("")
        lines.append("- AX nodes across all passes: **\(nodes.count)**")
        lines.append("- Identified elements: **\(identified.count)**")
        lines.append("- Focused element: `\(focusedIdentifier.isEmpty ? "(none)" : focusedIdentifier)` role `\(focusedRole)`")
        lines.append("- Focused window: `\(focusedWindow)`")
        lines.append("- Verdict: **\(failures.isEmpty ? "PASS" : "FAIL")**")
        lines.append("")
        lines.append("## Pass coverage")
        lines.append("")
        for line in coverage { lines.append("- \(line)") }
        if !failures.isEmpty {
            lines.append("")
            lines.append("### Failures")
            for failure in failures { lines.append("- \(failure)") }
        }
        lines.append("")
        lines.append("## Identified elements")
        lines.append("")
        lines.append("| Identifier | Role | Spoken name (description / value) | Help |")
        lines.append("|---|---|---|---|")
        for node in identified.sorted(by: { $0.identifier < $1.identifier }) {
            let spoken = [node.description, node.value, node.title]
                .first { !$0.isEmpty } ?? "_(empty)_"
            lines.append("| `\(node.identifier)` | \(node.role) | \(escape(spoken)) | \(escape(node.help)) |")
        }
        lines.append("")
        lines.append("## Full AX tree")
        lines.append("")
        lines.append("> Passes are concatenated: Aggregate inspector, Unpivot inspector, Learning")
        lines.append("> (card + hint), Learning with a dismissed hint (chip), then the Learn-more sheet.")
        lines.append("")
        lines.append("```text")
        for node in nodes {
            let indent = String(repeating: "  ", count: node.depth)
            let fields = [
                node.role,
                node.identifier.isEmpty ? nil : "id=\(node.identifier)",
                node.description.isEmpty ? nil : "desc=\(node.description)",
                node.value.isEmpty ? nil : "value=\(node.value)",
                node.help.isEmpty ? nil : "help=\(node.help)",
                node.focused ? "FOCUSED" : nil,
            ].compactMap { $0 }.joined(separator: " ")
            lines.append("\(indent)\(fields)")
        }
        lines.append("```")
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\n", with: " ")
    }

    private func collect(_ element: AXUIElement, depth: Int, into nodes: inout [AXNode]) {
        guard depth < 14 else { return }
        nodes.append(AXNode(
            depth: depth,
            role: string(element, kAXRoleAttribute),
            subrole: string(element, kAXSubroleAttribute),
            title: string(element, kAXTitleAttribute),
            description: string(element, kAXDescriptionAttribute),
            value: string(element, kAXValueAttribute),
            identifier: string(element, kAXIdentifierAttribute),
            help: string(element, kAXHelpAttribute),
            focused: (copy(element, kAXFocusedAttribute) as? Bool) ?? false
        ))
        if let children = copy(element, kAXChildrenAttribute) as? [AXUIElement] {
            for child in children { collect(child, depth: depth + 1, into: &nodes) }
        }
    }

    private func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = copy(element, attribute) else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    private func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String {
        if let value = copy(element, attribute) as? String { return value }
        if let value = copy(element, attribute) as? NSNumber { return value.stringValue }
        return ""
    }

    private enum AuditError: Error {
        case noNode
        case noWindow
    }
}
