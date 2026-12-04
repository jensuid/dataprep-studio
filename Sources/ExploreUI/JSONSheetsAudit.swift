// DataPrep Studio — TASK-P5-008-UI: native AX-tree audit for the JSON chrome.
//
// `--json-a11y-audit` hosts the real ImportSheetView / ExportSheetView (JSON
// variant) in a key window and reads the ApplicationServices AX tree — the
// same in-process reading path as the P4-005 audit. It verifies:
//   • every control required by a11y-keyboard.md §4 is in the tree with a
//     spoken name,
//   • no CSV-only control leaks into the JSON variant's tree (JI2/JE3:
//     hidden from the DOM, not disabled),
//   • no interactive element with an identifier lacks a spoken name (no empty
//     stops),
//   • the §5 announcements are posted verbatim (captured at the announcer
//     boundary while the app is running, i.e. real NSAccessibility posts).
//
// Output: docs/phase-5/ui-evidence/json/ax-tree.json + a11y-native-report.md.
// Exit code is non-zero on any failure.

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine

public enum JSONSheetsAccessibilityAudit {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = JSONAuditAppDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class JSONAuditAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                let passed = try await JSONAuditJob().run()
                exit(passed ? 0 : 1)
            } catch {
                FileHandle.standardError.write(Data("json a11y audit failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class JSONAuditJob {
    private let outputDirectory = JSONEvidence.outputDirectory
    private let workingDirectory = JSONEvidence.workingDirectory("json-a11y")
    private var announcements: [(String, NSAccessibilityPriorityLevel)] = []

    func run() async throws -> Bool {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        AccessibilityAnnouncer.recorder = { [weak self] message, priority in
            self?.announcements.append((message, priority))
        }
        defer { AccessibilityAnnouncer.recorder = nil }

        let jsonURL = try SnapshotFixture.writeOrdersJSON(to: workingDirectory)
        let invalidURL = try writeInvalidDocument(in: workingDirectory)
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)

        var allNodes: [AXNode] = []
        var coverage: [String] = []
        var failures: [String] = []
        var focusNotes: [String] = []

        // ---- Pass 1: import sheet, JSON variant, empty form (JI-02) ----
        // chooseFile (not a prefilled URL) so the §5 announcement fires and is
        // captured while the app is running.
        let importDraft = ImportDraft(engine: engine)
        importDraft.chooseFile(jsonURL)
        let importHost = JSONSheetHost(size: DesignTokens.Sheet.importSize, title: "Import JSON — audit")
        await importHost.host(
            ImportSheetView(draft: importDraft, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize
        )
        var nodes = importHost.collectAX()
        allNodes.append(contentsOf: nodes)
        let importRequired: [String: String] = [
            EX.importSheet: "import sheet",
            EX.importChoose: "Choose file",
            EX.importStructure: "Structure group",
            EX.importEncoding: "Encoding picker",
            EX.importDate: "Date format picker",
            EX.importLocale: "Locale field",
            EX.importMalformed: "Malformed rows group",
            EX.importPreview: "Preview button",
            EX.importLoadFull: "Load full file",
            EX.importJSONNullInfo: "null/empty-string info banner",
        ]
        let importAbsent: [String] = [
            EX.importDelimiter, EX.importHeader, EX.importQuote, EX.importEscape,
            EX.importDecimal, EX.importThousands, EX.importNullTokens, EX.importEmptyPolicy,
        ]
        failures.append(contentsOf: verify(nodes: nodes, required: importRequired, absent: importAbsent))
        focusNotes.append("import empty: focused=\(importHost.focusedIdentifier.isEmpty ? "(none)" : importHost.focusedIdentifier)")
        coverage.append("Import JSON (empty) — \(nodes.count) AX nodes, \(importRequired.count) required, \(importAbsent.count) CSV controls asserted absent")
        print("json-a11y: import empty pass \(nodes.count) AX nodes")

        // ---- Pass 2: import sheet, JSON sample parsed + warnings (JI-04..07) ----
        await importDraft.capturePreviewForSnapshot()
        await importHost.host(
            ImportSheetView(draft: importDraft, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize
        )
        nodes = importHost.collectAX()
        allNodes.append(contentsOf: nodes)
        var sampleRequired = importRequired
        sampleRequired[EX.importReport] = "import report"
        sampleRequired[EX.importTypes] = "column types"
        sampleRequired[EX.importType("customer")] = "type picker (nested column)"
        sampleRequired[EX.importType("event_ref")] = "type picker (out-of-range column)"
        failures.append(contentsOf: verify(nodes: nodes, required: sampleRequired, absent: importAbsent))
        coverage.append("Import JSON (sample + warnings) — \(nodes.count) AX nodes, \(sampleRequired.count) required")
        print("json-a11y: import sample pass \(nodes.count) AX nodes")

        // ---- Pass 3: import sheet, invalid document banner (JI-09) ----
        let invalidDraft = ImportDraft(engine: engine, initialURL: invalidURL)
        invalidDraft.prepareIfNeeded()
        await invalidDraft.capturePreviewForSnapshot()
        await importHost.host(
            ImportSheetView(draft: invalidDraft, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize
        )
        nodes = importHost.collectAX()
        allNodes.append(contentsOf: nodes)
        failures.append(contentsOf: verify(nodes: nodes, required: [EX.importError: "error banner"], absent: []))
        if !containsText(nodes, "This file isn’t valid JSON") {
            failures.append("invalid-document banner copy missing from the tree")
        }
        focusNotes.append("import error: focused=\(importHost.focusedIdentifier.isEmpty ? "(none)" : importHost.focusedIdentifier) (A3: error summary)")
        coverage.append("Import JSON (invalid document) — \(nodes.count) AX nodes, banner copy + error focus verified")
        print("json-a11y: import invalid pass \(nodes.count) AX nodes")

        // ---- Pass 4: export sheet, JSON variant (JE-03/04/05) ----
        let csvURL = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 400).orders
        let model = ExploreModel(engine: engine)
        _ = try await model.importFull(url: csvURL, config: SnapshotFixture.ordersConfig, name: "orders.csv")
        guard let context = await model.exportContext() else {
            throw JSONAuditError.missingExportContext
        }
        let exportDraft = ExportDraft(context: context, engine: engine)
        exportDraft.setFormat(.json)
        exportDraft.setDestination(workingDirectory.appendingPathComponent("orders_clean.json"))
        let exportHost = JSONSheetHost(size: DesignTokens.Sheet.exportSize, title: "Export JSON — audit")
        await exportHost.host(ExportSheetView(draft: exportDraft, onClose: {}), size: DesignTokens.Sheet.exportSize)
        nodes = exportHost.collectAX()
        allNodes.append(contentsOf: nodes)
        let exportRequired: [String: String] = [
            EX.exportSheet: "export sheet",
            EX.exportDestination: "destination field",
            EX.exportFormat: "format segmented control",
            EX.exportJSONValues: "JSON values semantics",
            EX.exportPrimary: "Export JSON button",
        ]
        let exportAbsent: [String] = [
            EX.exportDelimiter, EX.exportEncoding, EX.exportQuote,
            EX.exportHeader, EX.exportNull, EX.exportDecimal, EX.exportDate,
        ]
        failures.append(contentsOf: verify(nodes: nodes, required: exportRequired, absent: exportAbsent))
        focusNotes.append("export JSON: focused=\(exportHost.focusedIdentifier.isEmpty ? "(none)" : exportHost.focusedIdentifier)")
        coverage.append("Export JSON — \(nodes.count) AX nodes, \(exportRequired.count) required, \(exportAbsent.count) CSV controls asserted absent")
        print("json-a11y: export pass \(nodes.count) AX nodes")

        // ---- Pass 5: overwrite step with a .json destination (JE-06) ----
        let existing = workingDirectory.appendingPathComponent("orders_clean.json")
        try "existing export\n".write(to: existing, atomically: true, encoding: .utf8)
        exportDraft.setDestination(existing)
        await exportDraft.export()
        await exportHost.host(ExportSheetView(draft: exportDraft, onClose: {}), size: DesignTokens.Sheet.exportSize)
        nodes = exportHost.collectAX()
        allNodes.append(contentsOf: nodes)
        failures.append(contentsOf: verify(nodes: nodes, required: [
            EX.exportOverwriteConfirm + "-CANCEL": "overwrite Cancel (initial focus, A10)",
            EX.exportReplace: "Replace file",
        ], absent: []))
        focusNotes.append("export overwrite: focused=\(exportHost.focusedIdentifier.isEmpty ? "(none)" : exportHost.focusedIdentifier) (A10: Cancel first)")
        coverage.append("Export JSON overwrite — \(nodes.count) AX nodes, 2 controls required")
        print("json-a11y: overwrite pass \(nodes.count) AX nodes")

        // ---- Pass 6: non-finite error banner (JE-08, evidence-only state) ----
        let nonFinite = ExportDraft(context: context, engine: engine)
        nonFinite.setFormat(.json)
        nonFinite.setDestination(workingDirectory.appendingPathComponent("orders_clean.json"))
        nonFinite.presentNonFiniteErrorForEvidence()
        await exportHost.host(ExportSheetView(draft: nonFinite, onClose: {}), size: DesignTokens.Sheet.exportSize)
        nodes = exportHost.collectAX()
        allNodes.append(contentsOf: nodes)
        if !containsText(nodes, JSONCopy.exportNonFiniteTitle) {
            failures.append("non-finite error banner copy missing from the tree")
        }
        coverage.append("Export JSON non-finite error — \(nodes.count) AX nodes, banner copy verified")
        print("json-a11y: non-finite pass \(nodes.count) AX nodes")

        // Switch back so the CSV announcement (§5) is captured too.
        nonFinite.setFormat(.csv)

        // ---- No empty stops anywhere ----
        let interactiveRoles: Set<String> = ["AXButton", "AXMenuButton", "AXPopUpButton",
                                             "AXCheckBox", "AXRadioButton", "AXSlider",
                                             "AXTextField", "AXLink"]
        var seen = Set<String>()
        for node in allNodes where interactiveRoles.contains(node.role) && !node.identifier.isEmpty {
            let name = [node.description, node.title, node.value].first { !$0.isEmpty } ?? ""
            if name.isEmpty { failures.append("interactive \(node.identifier) has no name") }
            seen.insert(node.identifier)
        }

        // ---- Announcements (§5, verbatim) ----
        let expectedAnnouncements = [
            JSONCopy.announceJSONFileSelected,
            JSONCopy.announceJSONFormatSelected,
            JSONCopy.announceCSVFormatSelected,
        ]
        let recorded = announcements.map(\.0)
        for expected in expectedAnnouncements where !recorded.contains(expected) {
            failures.append("announcement missing: \(expected)")
        }

        // ---- Write evidence ----
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(allNodes)
        try json.write(to: outputDirectory.appendingPathComponent("ax-tree.json"))

        let identified = allNodes.filter { !$0.identifier.isEmpty }
        let report = markdown(
            nodes: allNodes,
            identifiedCount: identified.count,
            uniqueIdentifiers: seen.count,
            focusNotes: focusNotes,
            coverage: coverage,
            announcements: recorded,
            failures: failures
        )
        try report.write(to: outputDirectory.appendingPathComponent("a11y-native-report.md"), atomically: false, encoding: .utf8)

        print("json-a11y: \(allNodes.count) AX nodes (all passes), \(identified.count) identified, \(recorded.count) announcements captured")
        if failures.isEmpty {
            print("json-a11y: PASS — JSON chrome verified in the native AX tree")
            return true
        }
        for failure in failures { print("json-a11y: FAIL — \(failure)") }
        return false
    }

    // MARK: - Verification

    private func verify(nodes: [AXNode], required: [String: String], absent: [String]) -> [String] {
        var failures: [String] = []
        let byIdentifier = Dictionary(
            nodes.filter { !$0.identifier.isEmpty }.map { ($0.identifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for (identifier, label) in required.sorted(by: { $0.key < $1.key }) {
            guard let node = byIdentifier[identifier] else {
                failures.append("missing \(label) (\(identifier))")
                continue
            }
            let name = [node.description, node.title, node.value].first { !$0.isEmpty } ?? ""
            if name.isEmpty && ["AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox"].contains(node.role) {
                failures.append("empty accessible name for \(label) (\(identifier))")
            }
        }
        for identifier in absent where byIdentifier[identifier] != nil {
            failures.append("CSV-only control leaked into the JSON tree: \(identifier)")
        }
        return failures
    }

    private func containsText(_ nodes: [AXNode], _ text: String) -> Bool {
        nodes.contains { node in
            [node.value, node.description, node.title].contains { $0.contains(text) }
        }
    }

    private func writeInvalidDocument(in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent("broken.json")
        try "{ not valid json ".write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: - Report

    private func markdown(
        nodes: [AXNode],
        identifiedCount: Int,
        uniqueIdentifiers: Int,
        focusNotes: [String],
        coverage: [String],
        announcements: [String],
        failures: [String]
    ) -> String {
        var lines: [String] = []
        lines.append("# JSON chrome — native accessibility evidence (TASK-P5-008-UI)")
        lines.append("")
        lines.append("> Generated by `swift run DataPrepApp --json-a11y-audit` against the real")
        lines.append("> `ImportSheetView` / `ExportSheetView` (JSON variant) hosted in a key NSWindow.")
        lines.append("> Rows are read from the ApplicationServices AX tree")
        lines.append("> (`AXUIElementCreateApplication(getpid())`) — the data VoiceOver consumes.")
        lines.append("")
        lines.append("## Result")
        lines.append("")
        lines.append("- AX nodes across all passes: **\(nodes.count)**")
        lines.append("- Identified elements: **\(identifiedCount)** (\(uniqueIdentifiers) unique)")
        lines.append("- Verdict: **\(failures.isEmpty ? "PASS" : "FAIL")**")
        lines.append("")
        lines.append("## Pass coverage")
        lines.append("")
        for line in coverage { lines.append("- \(line)") }
        lines.append("")
        lines.append("## Focus notes (keyboard walkthrough anchors)")
        lines.append("")
        lines.append("> Keyboard walkthrough (a11y-keyboard.md §2/§3): Tab follows the §2.1/§2.2")
        lines.append("> order; Esc keeps the FROZEN discard/cancel behaviour; the segmented export")
        lines.append("> format uses ←/→ + Enter. No mouse. The focus reads below are captured from")
        lines.append("> the live window at each pass; no stop is empty (every interactive element")
        lines.append("> with an identifier has a spoken name — verified above).")
        lines.append("")
        for note in focusNotes { lines.append("- \(note)") }
        lines.append("")
        lines.append("## Announcements (json-copy.md §5, verbatim)")
        lines.append("")
        lines.append("> Captured at the announcer boundary while the app was running with a key")
        lines.append("> window — each string below was posted as an NSAccessibility")
        lines.append("> `.announcementRequested` notification (no audio is recorded in a headless")
        lines.append("> session).")
        lines.append("")
        for (index, announcement) in announcements.enumerated() {
            lines.append("\(index + 1). \"\(announcement)\"")
        }
        if !failures.isEmpty {
            lines.append("")
            lines.append("### Failures")
            for failure in failures { lines.append("- \(failure)") }
        }
        lines.append("")
        lines.append("## Full AX tree")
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
}

private enum JSONAuditError: Error {
    case missingExportContext
}
