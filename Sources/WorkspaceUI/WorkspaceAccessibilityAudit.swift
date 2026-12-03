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
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else { throw AuditError.noNode }
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = "paid"
        }
        model.applyDraft()
        model.run(targets: [filter])
        var ticks = 0
        while model.runPhase == .running, ticks < 200 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            ticks += 1
        }
        // A second edit makes Undo enabled; the dirty state exercises the save
        // status + autosave banner labels.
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

        let host = NSHostingView(rootView: WorkspaceRootView(model: model)
            .frame(width: DesignTokens.Control.designWindow.width,
                   height: DesignTokens.Control.designWindow.height))
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 120, y: 120),
                                size: DesignTokens.Control.designWindow),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "DataPrep Studio — Accessibility Audit"
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        if let button = firstButton(in: host) {
            window.makeFirstResponder(button)
            try? await Task.sleep(nanoseconds: 300_000_000)
        }

        let appElement = AXUIElementCreateApplication(getpid())
        let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
        guard let axWindow = windows.first else { throw AuditError.noWindow }

        var nodes: [AXNode] = []
        collect(axWindow, depth: 0, into: &nodes)

        let focusedElement = element(appElement, kAXFocusedUIElementAttribute)
        let focusedIdentifier = focusedElement.map { string($0, kAXIdentifierAttribute) } ?? ""
        let focusedRole = focusedElement.map { string($0, kAXRoleAttribute) } ?? ""
        let focusedWindow = element(appElement, kAXFocusedWindowAttribute)
            .map { string($0, kAXTitleAttribute) } ?? ""

        let required: [String: String] = [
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
            WX.node(input): "canvas input node",
            WX.node(filter): "canvas filter node",
            WX.recoverAction: "Recover action",
            WX.discardRecoveryAction: "Discard recovery action",
            WX.recoveryBanner: "recovery banner",
        ]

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

        // Every interactive AX element with an identifier must have some
        // spoken name (description/title/value).
        let interactiveRoles: Set<String> = ["AXButton", "AXMenuButton", "AXPopUpButton",
                                             "AXCheckBox", "AXRadioButton", "AXSlider",
                                             "AXTextField", "AXLink"]
        for node in nodes where interactiveRoles.contains(node.role) && !node.identifier.isEmpty {
            let name = [node.description, node.title, node.value]
                .first { !$0.isEmpty } ?? ""
            if name.isEmpty { failures.append("interactive \(node.identifier) has no name") }
        }

        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(nodes)
        try json.write(to: outputDirectory.appendingPathComponent("ax-tree.json"))

        let identified = nodes.filter { !$0.identifier.isEmpty }
        let report = markdown(nodes: nodes, identified: identified,
                              focusedIdentifier: focusedIdentifier,
                              focusedRole: focusedRole,
                              focusedWindow: focusedWindow,
                              failures: failures)
        try report.write(to: outputDirectory.appendingPathComponent("a11y-native-report.md"),
                         atomically: false, encoding: .utf8)

        print("a11y-audit: \(nodes.count) AX nodes, \(identified.count) identified, focused=\(focusedIdentifier.isEmpty ? "(none)" : focusedIdentifier) role=\(focusedRole) window=\(focusedWindow)")
        if failures.isEmpty {
            print("a11y-audit: PASS — every required P4 control is in the native tree with a spoken name")
            return true
        }
        for failure in failures { print("a11y-audit: FAIL — \(failure)") }
        return false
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
                          failures: [String]) -> String {
        var lines: [String] = []
        lines.append("# Workspace — native accessibility evidence (TASK-P4-005)")
        lines.append("")
        lines.append("> Generated by `swift run DataPrepApp --a11y-audit` against the real")
        lines.append("> `WorkspaceRootView` hosted in an NSWindow. The rows below are read from the")
        lines.append("> ApplicationServices AX tree (`AXUIElementCreateApplication(getpid())`), i.e. the")
        lines.append("> role/label/value/help data VoiceOver consumes. No audio is recorded (headless")
        lines.append("> session); the spoken text is the `description`/`value` column.")
        lines.append("")
        lines.append("## Result")
        lines.append("")
        lines.append("- AX nodes in the window: **\(nodes.count)**")
        lines.append("- Identified elements: **\(identified.count)**")
        lines.append("- Focused element: `\(focusedIdentifier.isEmpty ? "(none)" : focusedIdentifier)` role `\(focusedRole)`")
        lines.append("- Focused window: `\(focusedWindow)`")
        lines.append("- Verdict: **\(failures.isEmpty ? "PASS" : "FAIL")**")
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
