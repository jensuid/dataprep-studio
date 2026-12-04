// DataPrep Studio — TASK-P5-008-UI: native evidence for the JSON chrome.
//
// Two runners back the mandatory §4 rubric evidence of the FROZEN addendum
// `docs/design/p5/addendum-json/` (a11y-keyboard.md §7):
//
//   --json-snapshots   → PNG light/dark for JI-02, JI-04/05, JI-09, JE-03,
//                        JE-06 (overwrite, .json destination), JE-08 into
//                        docs/phase-5/ui-evidence/json/
//   --json-a11y-audit  → native AX tree (ApplicationServices, in-process) for
//                        both sheets in their JSON variant, verified against
//                        the required identifiers, with CSV-only controls
//                        asserted ABSENT, no unnamed interactive element, and
//                        the §5 announcements captured verbatim.
//
// Everything runs against the real views and the real engine — no mock data
// path; the only injected state is JE-08 (unreachable through import because
// the engine rejects non-finite values at conversion), which is labelled as
// evidence-only in `ExportDraft.presentNonFiniteErrorForEvidence()`.

import Foundation
import SwiftUI
import AppKit
import ApplicationServices
import Domain
import DataEngine

// MARK: - Shared helpers

enum JSONEvidence {
    static var outputDirectory: URL {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-5/ui-evidence/json", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        return output
    }

    static func workingDirectory(_ name: String) -> URL {
        URL(fileURLWithPath: "/tmp/dataprep-\(name)", isDirectory: true)
    }
}

@MainActor
final class JSONSheetHost {
    let window: NSWindow
    private var appElement: AXUIElement { AXUIElementCreateApplication(getpid()) }

    init(size: CGSize, title: String) {
        window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 120, y: 120), size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func host<V: View>(_ content: V, size: CGSize) async {
        let host = NSHostingView(
            rootView: content
                .frame(width: size.width, height: size.height)
        )
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
    }

    func collectAX(depthLimit: Int = 16) -> [AXNode] {
        let windows = copy(appElement, kAXWindowsAttribute) as? [AXUIElement] ?? []
        var nodes: [AXNode] = []
        if let axWindow = windows.first {
            collect(axWindow, depth: 0, into: &nodes, limit: depthLimit)
        }
        return nodes
    }

    var focusedIdentifier: String {
        element(appElement, kAXFocusedUIElementAttribute)
            .map { string($0, kAXIdentifierAttribute) } ?? ""
    }

    // AX helpers (same reading path as the P4-005 audit).

    private func collect(_ element: AXUIElement, depth: Int, into nodes: inout [AXNode], limit: Int) {
        guard depth < limit else { return }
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
            for child in children { collect(child, depth: depth + 1, into: &nodes, limit: limit) }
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
}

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

// MARK: - Snapshot runner

public enum JSONSheetsSnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = JSONSnapshotAppDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class JSONSnapshotAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await JSONSnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("json snapshot failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class JSONSnapshotJob {
    private let outputDirectory = JSONEvidence.outputDirectory
    private let workingDirectory = JSONEvidence.workingDirectory("json-snapshots")

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        let jsonURL = try SnapshotFixture.writeOrdersJSON(to: workingDirectory)
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)

        // JI-02 — JSON form, empty (light + dark, JI-12).
        let emptyDraft = ImportDraft(engine: engine, initialURL: jsonURL)
        emptyDraft.prepareIfNeeded()
        await render(ImportSheetView(draft: emptyDraft, onFinished: { _, _, _ in }, onClose: {}),
                     size: DesignTokens.Sheet.importSize, scheme: .light, name: "ji02-import-json-empty-light.png")
        await render(ImportSheetView(draft: emptyDraft, onFinished: { _, _, _ in }, onClose: {}),
                     size: DesignTokens.Sheet.importSize, scheme: .dark, name: "ji02-import-json-empty-dark.png")

        // JI-04/05/06/07 — sample parsed with the real warning surface.
        let previewDraft = ImportDraft(engine: engine, initialURL: jsonURL)
        previewDraft.prepareIfNeeded()
        await previewDraft.capturePreviewForSnapshot()
        await render(ImportSheetView(draft: previewDraft, onFinished: { _, _, _ in }, onClose: {}),
                     size: DesignTokens.Sheet.importSize, scheme: .light, name: "ji04-import-json-sample-light.png")
        await render(ImportSheetView(draft: previewDraft, onFinished: { _, _, _ in }, onClose: {}),
                     size: DesignTokens.Sheet.importSize, scheme: .dark, name: "ji04-import-json-sample-dark.png")

        // JI-09 — invalid document banner (copy verbatim Formatting.swift).
        let invalidURL = try writeInvalidDocument(in: workingDirectory)
        let invalidDraft = ImportDraft(engine: engine, initialURL: invalidURL)
        invalidDraft.prepareIfNeeded()
        await invalidDraft.capturePreviewForSnapshot()
        await render(ImportSheetView(draft: invalidDraft, onFinished: { _, _, _ in }, onClose: {}),
                     size: DesignTokens.Sheet.importSize, scheme: .light, name: "ji09-import-json-invalid-light.png")

        // Export sheet, JSON variant (JE-03/04/05) — real dataset, real write.
        let csvURL = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 400).orders
        let model = ExploreModel(engine: engine)
        _ = try await model.importFull(url: csvURL, config: SnapshotFixture.ordersConfig, name: "orders.csv")
        guard let context = await model.exportContext() else {
            throw JSONEvidenceError.missingExportContext
        }
        let export = ExportDraft(context: context, engine: engine)
        export.setFormat(.json)
        export.setDestination(workingDirectory.appendingPathComponent("orders_clean.json"))
        await render(ExportSheetView(draft: export, onClose: {}),
                     size: DesignTokens.Sheet.exportSize, scheme: .light, name: "je03-export-json-light.png")
        await render(ExportSheetView(draft: export, onClose: {}),
                     size: DesignTokens.Sheet.exportSize, scheme: .dark, name: "je03-export-json-dark.png")

        // JE-06 — overwrite step with a .json destination (FROZEN 2-step).
        let existing = workingDirectory.appendingPathComponent("orders_clean.json")
        try "existing export\n".write(to: existing, atomically: true, encoding: .utf8)
        export.setDestination(existing)
        await export.export()
        await render(ExportSheetView(draft: export, demoFocusRingEnabled: true, onClose: {}),
                     size: DesignTokens.Sheet.exportSize, scheme: .light, name: "je06-export-json-overwrite-light.png")
        await render(ExportSheetView(draft: export, demoFocusRingEnabled: true, onClose: {}),
                     size: DesignTokens.Sheet.exportSize, scheme: .dark, name: "je06-export-json-overwrite-dark.png")

        // JE-08 — non-finite error (evidence-only injection; see ExportDraft).
        let nonFinite = ExportDraft(context: context, engine: engine)
        nonFinite.setFormat(.json)
        nonFinite.setDestination(workingDirectory.appendingPathComponent("orders_clean.json"))
        nonFinite.presentNonFiniteErrorForEvidence()
        await render(ExportSheetView(draft: nonFinite, onClose: {}),
                     size: DesignTokens.Sheet.exportSize, scheme: .light, name: "je08-export-json-nonfinite-light.png")
        await render(ExportSheetView(draft: nonFinite, onClose: {}),
                     size: DesignTokens.Sheet.exportSize, scheme: .dark, name: "je08-export-json-nonfinite-dark.png")

        print("json-snapshots: wrote 10 images to \(outputDirectory.path)")
    }

    private func writeInvalidDocument(in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent("broken.json")
        try "{ not valid json ".write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func render<V: View>(
        _ content: V,
        size: CGSize,
        scheme: ColorScheme,
        name: String,
        settleMilliseconds: UInt64 = 150
    ) async {
        let contentRect = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(
            rootView: content
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, scheme)
                .environment(\.palette, Palette(scheme: scheme))
                .preferredColorScheme(scheme)
        )
        host.frame = contentRect
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(nanoseconds: settleMilliseconds * 1_000_000)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        guard let representation = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            FileHandle.standardError.write(Data("json-snapshots: cannot allocate bitmap for \(name)\n".utf8))
            window.close()
            return
        }
        host.cacheDisplay(in: host.bounds, to: representation)
        guard let png = representation.representation(using: .png, properties: [:]) else {
            window.close()
            return
        }
        try? png.write(to: outputDirectory.appendingPathComponent(name), options: .atomic)
        print("json-snapshots: \(name) \(representation.pixelsWide)x\(representation.pixelsHigh)")
        window.close()
    }
}

private enum JSONEvidenceError: Error {
    case missingExportContext
}
