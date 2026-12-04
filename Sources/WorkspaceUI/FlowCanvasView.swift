// DataPrep Studio — Workspace (P3): flow canvas.
//
// Node cards follow tokens.md §2–§3; edges are cubic beziers. Pan is a drag on
// the background, zoom is pinch or the explicit controls (25–200%), and Fit is
// always visible (the design forbids gesture-only navigation). Connect is
// click-port → click-port, with the keyboard/menu alternative in Flow Outline.

import SwiftUI
import AppKit
import Domain
import ExploreUI

public struct FlowCanvasView: View {
    @ObservedObject var model: WorkspaceModel
    @Environment(\.palette) private var palette

    public var onAddData: () -> Void

    @State private var canvasSize: CGSize = .zero
    @State private var dragStart: CGSize?
    @State private var magnifyStart: Double?
    @State private var hoverPoint: CGPoint?

    public init(model: WorkspaceModel, onAddData: @escaping () -> Void) {
        self.model = model
        self.onAddData = onAddData
    }

    private var zoom: Double { model.zoom }
    private let contentSize = CGSize(width: 1800, height: 1200)

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                palette.surfaceMuted
                grid
                    .contentShape(Rectangle())
                    .gesture(panGesture)
                    .onTapGesture {
                        if model.connectingFrom != nil {
                            model.cancelConnection()
                        } else {
                            model.selectNode(nil)
                        }
                    }
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point): hoverPoint = point
                        case .ended: hoverPoint = nil
                        }
                    }

                content
                    .scaleEffect(zoom, anchor: .topLeading)
                    .offset(x: model.panOffset.width, y: model.panOffset.height)

                if !model.hasNodes {
                    emptyState
                }
                topStrip
                controls
                hint
            }
            .clipped()
            .onAppear {
                canvasSize = geo.size
                performFit()
            }
            .onChange(of: geo.size) { newValue in
                canvasSize = newValue
                performFit()
            }
            .onChange(of: model.fitRequest) { _ in performFit() }
            .onChange(of: model.graph.nodes.count) { _ in performFit() }
            .simultaneousGesture(magnification)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(canvasAccessibilityLabel)
        .accessibilityIdentifier(WX.canvas)
    }

    private var canvasAccessibilityLabel: String {
        let count = model.graph.nodes.count
        if count == 0 { return "Flow canvas, empty" }
        return "Flow canvas, \(count) steps. Use the flow outline for a keyboard-complete list."
    }

    // MARK: - Background

    private var grid: some View {
        Canvas { context, size in
            let step: CGFloat = 16
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width {
                var y: CGFloat = 0
                while y <= size.height {
                    path.addEllipse(in: CGRect(x: x, y: y, width: 1, height: 1))
                    y += step
                }
                x += step
            }
            context.fill(path, with: .color(palette.border.opacity(0.4)))
        }
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if dragStart == nil { dragStart = model.panOffset }
                let start = dragStart ?? .zero
                model.panOffset = CGSize(
                    width: start.width + value.translation.width,
                    height: start.height + value.translation.height
                )
            }
            .onEnded { _ in dragStart = nil }
    }

    private var magnification: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                if magnifyStart == nil { magnifyStart = model.zoom }
                let start = magnifyStart ?? 1
                model.setZoom(start * Double(value))
            }
            .onEnded { _ in magnifyStart = nil }
    }

    // MARK: - Content (edges + nodes)

    private var content: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                drawEdges(context: &context)
                drawPendingConnection(context: &context)
            }
            .frame(width: contentSize.width, height: contentSize.height)

            ForEach(model.graph.nodes.values.sorted(by: { $0.position.y == $1.position.y ? $0.position.x < $1.position.x : $0.position.y < $1.position.y })) { node in
                nodeCard(node)
                    .offset(x: node.position.x, y: node.position.y)
            }
        }
        .frame(width: contentSize.width, height: contentSize.height, alignment: .topLeading)
    }

    private func nodeCard(_ node: FlowNode) -> some View {
        NodeCardView(
            node: node,
            status: model.statuses[node.id] ?? (node.isEnabled ? .idle : .disabled),
            summary: summary(for: node),
            isSelected: model.selection == node.id,
            isConnecting: model.connectingFrom == node.id,
            isConnectTarget: canReceiveConnection(node),
            pendingSource: model.connectingFrom,
            counts: counts(for: node),
            hasWarning: hasWarning(node),
            hasSecondInput: node.kind == .join || node.kind == .union,
            primaryInputConnected: model.orderedInputs(of: node.id).count > 0,
            secondInputConnected: model.orderedInputs(of: node.id).count > 1,
            onSelect: { model.selectNode(node.id) },
            onMove: { delta in
                model.moveNode(node.id, to: PointCodable(
                    x: max(0, node.position.x + delta.width),
                    y: max(0, node.position.y + delta.height)
                ))
            },
            onMoveEnded: { model.endNodeDrag() },
            onStartConnection: { model.beginConnection(from: node.id) },
            onFinishConnection: { model.connect(source: $0, target: node.id) }
        )
    }

    private func summary(for node: FlowNode) -> String {
        if node.kind == .input {
            if let source = model.sources.first(where: { $0.nodeID == node.id }) {
                return "\(source.rowCount.formatted()) × \(source.columnCount)"
            }
            return "Source file"
        }
        if node.kind == .output {
            if let result = model.results[node.id] { return "\(result.rowCount.formatted()) × \(result.columnCount)" }
            return "Final result"
        }
        guard var draft = node.operation.map({ operation -> OperationDraft in
            var draft = OperationDraft(kind: node.kind)
            draft.apply(operation)
            return draft
        }) else { return "Not configured" }
        draft.kind = node.kind
        let schema = inputSchema(for: node)
        return draft.summary(schema: schema)
    }

    private func counts(for node: FlowNode) -> String? {
        if let result = model.results[node.id] {
            return "\(result.rowCount.formatted()) × \(result.columnCount)"
        }
        if let source = model.sources.first(where: { $0.nodeID == node.id }) {
            return "\(source.rowCount.formatted()) × \(source.columnCount)"
        }
        return nil
    }

    private func inputSchema(for node: FlowNode) -> [ColumnSpec] {
        let inputs = model.orderedInputs(of: node.id)
        guard let first = inputs.first else { return [] }
        return model.results[first]?.schema ?? []
    }

    private func hasWarning(_ node: FlowNode) -> Bool {
        if let status = model.statuses[node.id] {
            if [.failed, .succeededWithWarnings, .stale].contains(status) { return true }
        }
        let required = node.kind.requiredInputCount ?? 0
        if model.orderedInputs(of: node.id).count < required { return true }
        return model.issues.contains { $0.nodeID == node.id && $0.severity == .error }
    }

    private func canReceiveConnection(_ node: FlowNode) -> Bool {
        guard let source = model.connectingFrom, source != node.id else { return false }
        return node.kind.mayHaveIncomingConnections
    }

    // MARK: - Edges

    private func drawEdges(context: inout GraphicsContext) {
        for edge in model.graph.edges {
            guard let source = model.graph.node(edge.source), let target = model.graph.node(edge.target) else { continue }
            let path = edgePath(from: source, to: target, targetPortID: edge.targetPortID)
            let isActive = model.selection == edge.source || model.selection == edge.target
            context.stroke(
                path,
                with: .color(isActive ? palette.accent : palette.textSecondary.opacity(0.55)),
                lineWidth: isActive ? 2 : 1.5
            )
        }
    }

    private func drawPendingConnection(context: inout GraphicsContext) {
        guard let sourceID = model.connectingFrom,
              let source = model.graph.node(sourceID),
              let pointer = hoverPoint else { return }
        let start = CGPoint(x: source.position.x + WorkspaceModel.nodeWidth,
                            y: source.position.y + WorkspaceModel.nodeHeight / 2)
        let end = CGPoint(
            x: (pointer.x - model.panOffset.width) / zoom,
            y: (pointer.y - model.panOffset.height) / zoom
        )
        var path = Path()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: start.x + 60, y: start.y),
            control2: CGPoint(x: end.x - 60, y: end.y)
        )
        context.stroke(path, with: .color(palette.accent), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
    }

    private func edgePath(from source: FlowNode, to target: FlowNode, targetPortID: String) -> Path {
        let start = CGPoint(x: source.position.x + WorkspaceModel.nodeWidth,
                            y: source.position.y + WorkspaceModel.nodeHeight / 2)
        let portIndex = GraphValidator.parseInputPortIndex(targetPortID) ?? 0
        let yOffset = target.kind == .join || target.kind == .union
            ? (portIndex == 0 ? -13.0 : 13.0)
            : 0
        let end = CGPoint(x: target.position.x,
                          y: target.position.y + WorkspaceModel.nodeHeight / 2 + yOffset)
        var path = Path()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: start.x + max(30, (end.x - start.x) / 2), y: start.y),
            control2: CGPoint(x: end.x - max(30, (end.x - start.x) / 2), y: end.y)
        )
        return path
    }

    // MARK: - Overlays

    private var topStrip: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            if let description = model.runningDescription {
                HStack(spacing: DesignTokens.Space.s2) {
                    ProgressView().controlSize(.mini)
                    Text(description)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    Button("Cancel") { model.cancelRun() }
                        .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                        .disabled(model.isCancelling)
                }
                .padding(.horizontal, DesignTokens.Space.s2)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
            }
            if let message = model.statusMessage {
                InlineBanner(kind: bannerKind(message.kind), title: message.title, detail: message.detail)
                    .frame(maxWidth: 560, alignment: .leading)
                    .overlay(alignment: .topTrailing) {
                        Button { model.statusMessage = nil } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss message")
                        .offset(x: 6, y: -6)
                    }
            }
            if let source = model.connectingFrom, model.graph.node(source) != nil {
                Text("Click a target input port · Esc to cancel")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, DesignTokens.Space.s2)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.accentMuted))
            }
        }
        .padding(DesignTokens.Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bannerKind(_ kind: StatusMessage.Kind) -> BannerKind {
        switch kind {
        case .info: return .info
        case .warning: return .warning
        case .error: return .error
        }
    }

    private var controls: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                HStack(spacing: 2) {
                    Button { model.zoomOut() } label: {
                        Image(systemName: "minus").font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                    .disabled(model.zoom <= 0.25)
                    .accessibilityLabel("Zoom out")
                    Text("\(Int((model.zoom * 100).rounded()))%")
                        .font(DesignTokens.font(.mono))
                        .foregroundColor(palette.textSecondary)
                        .frame(width: 40)
                    Button { model.zoomIn() } label: {
                        Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                    .disabled(model.zoom >= 2.0)
                    .accessibilityLabel("Zoom in")
                    Divider().frame(height: 14)
                    Button("Fit") {
                        performFit()
                    }
                    .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.height))
                    .accessibilityLabel("Fit flow to canvas")
                }
                .padding(.horizontal, 2)
                .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
                .padding(DesignTokens.Space.s3)
            }
        }
    }

    private var hint: some View {
        VStack {
            Spacer()
            HStack {
                Text("Drag background to pan · pinch to zoom")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .padding(DesignTokens.Space.s3)
                Spacer()
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: DesignTokens.Space.s3) {
            Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(palette.textSecondary)
            Text("Build a preparation flow")
                .font(DesignTokens.font(.title))
                .foregroundColor(palette.textPrimary)
            Text("Add data, then add steps. Every step previews before it runs.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textSecondary)
                .multilineTextAlignment(.center)
            Button("Add Data", action: onAddData)
                .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
        }
        .padding(DesignTokens.Space.s5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Fit

    private func performFit() {
        guard canvasSize.width > 40, canvasSize.height > 40, model.hasNodes else {
            model.setZoom(1.0)
            model.panOffset = .zero
            return
        }
        let scale = model.fitScale(canvasSize: canvasSize)
        model.setZoom(scale)
        let bounds = model.contentBounds
        let scaledWidth = bounds.width * scale
        let scaledHeight = bounds.height * scale
        let x = max(DesignTokens.Space.s3, (canvasSize.width - scaledWidth) / 2 - bounds.minX * scale)
        let y = max(DesignTokens.Space.s3, (canvasSize.height - scaledHeight) / 2 - bounds.minY * scale)
        model.panOffset = CGSize(width: x, height: y)
    }
}

// MARK: - Node card

public struct NodeCardView: View {
    @Environment(\.palette) private var palette

    public let node: FlowNode
    public let status: NodeExecutionStatus
    public let summary: String
    public let isSelected: Bool
    public let isConnecting: Bool
    public let isConnectTarget: Bool
    public let pendingSource: NodeID?
    public let counts: String?
    public let hasWarning: Bool
    public let hasSecondInput: Bool
    public let primaryInputConnected: Bool
    public let secondInputConnected: Bool

    public let onSelect: () -> Void
    public let onMove: (CGSize) -> Void
    public let onMoveEnded: () -> Void
    public let onStartConnection: () -> Void
    public let onFinishConnection: (NodeID) -> Bool

    @State private var lastDrag: CGSize = .zero
    @State private var isHovering = false

    public init(
        node: FlowNode,
        status: NodeExecutionStatus,
        summary: String,
        isSelected: Bool,
        isConnecting: Bool,
        isConnectTarget: Bool,
        pendingSource: NodeID?,
        counts: String?,
        hasWarning: Bool,
        hasSecondInput: Bool,
        primaryInputConnected: Bool,
        secondInputConnected: Bool,
        onSelect: @escaping () -> Void,
        onMove: @escaping (CGSize) -> Void,
        onMoveEnded: @escaping () -> Void = {},
        onStartConnection: @escaping () -> Void,
        onFinishConnection: @escaping (NodeID) -> Bool
    ) {
        self.node = node
        self.status = status
        self.summary = summary
        self.isSelected = isSelected
        self.isConnecting = isConnecting
        self.isConnectTarget = isConnectTarget
        self.pendingSource = pendingSource
        self.counts = counts
        self.hasWarning = hasWarning
        self.hasSecondInput = hasSecondInput
        self.primaryInputConnected = primaryInputConnected
        self.secondInputConnected = secondInputConnected
        self.onSelect = onSelect
        self.onMove = onMove
        self.onMoveEnded = onMoveEnded
        self.onStartConnection = onStartConnection
        self.onFinishConnection = onFinishConnection
    }

    private var style: NodeStyle { NodeStyles.style(for: node.kind) }
    private var statusStyle: NodeStatusStyle { NodeStatusStyles.style(for: status) }
    private var isDisabled: Bool { !node.isEnabled }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: style.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(style.color(palette))
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(node.title)
                        .font(DesignTokens.font(.section))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(summary)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    HStack(spacing: 4) {
                        if let counts {
                            Text(counts)
                                .font(DesignTokens.font(.mono))
                                .foregroundColor(palette.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 2)
                        if hasWarning {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 9))
                                .foregroundColor(status == .failed ? palette.error : palette.warning)
                                .accessibilityHidden(true)
                        }
                        statusBadge
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .padding(.top, 8)
            .frame(width: WorkspaceModel.nodeWidth, height: WorkspaceModel.nodeHeight, alignment: .topLeading)

            outputPort
            inputPorts
        }
        .frame(width: WorkspaceModel.nodeWidth, height: WorkspaceModel.nodeHeight)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .fill(isSelected ? palette.accentMuted : palette.surface)
                .shadow(color: Color.black.opacity(0.10), radius: 2, x: 0, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(isSelected ? palette.accent : (isConnectTarget ? palette.accent : palette.border),
                              lineWidth: isSelected || isConnectTarget ? 2 : 1)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(style.color(palette))
                .frame(width: 3)
                .padding(.vertical, 1)
        }
        .opacity(isDisabled ? 0.55 : 1)
        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
        .onTapGesture {
            if let source = pendingSource, node.kind.mayHaveIncomingConnections {
                _ = onFinishConnection(source)
            } else {
                onSelect()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { value in
                    // HANG-1: a Command-click was being recognised as a drag;
                    // every tiny delta mutated the graph and re-rendered the
                    // card under the pointer indefinitely. Command is not a
                    // node-drag modifier in this app, so ignore it here.
                    guard !NSEvent.modifierFlags.contains(.command) else { return }
                    let delta = CGSize(
                        width: value.translation.width - lastDrag.width,
                        height: value.translation.height - lastDrag.height
                    )
                    lastDrag = value.translation
                    onMove(delta)
                }
                .onEnded { _ in
                    guard !NSEvent.modifierFlags.contains(.command) else { return }
                    lastDrag = .zero
                    onMoveEnded()
                }
        )
        .focusRing(palette, isActive: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(WX.node(node.id))
        .help("\(style.label) · \(statusStyle.label)")
    }

    private var statusBadge: some View {
        HStack(spacing: 3) {
            if status == .running {
                ProgressView().controlSize(.mini).scaleEffect(0.7)
            }
            // No leading dot for static states: a 7 pt circle next to the node
            // looked like a fourth port (owner feedback 2026-12-04). The text
            // and its colour already carry the status.
            Text(statusStyle.shortLabel)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(palette.color(statusStyle.textColor))
                .lineLimit(1)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 1)
        .background(Capsule().fill(palette.surfaceMuted))
        .overlay(Capsule().strokeBorder(palette.border))
        .help(statusStyle.label)
        .accessibilityHidden(true)
    }

    private var outputPort: some View {
        Group {
            if node.kind.mayHaveOutgoingConnections {
                Button(action: onStartConnection) {
                    Circle()
                        .fill(palette.surface)
                        .overlay(Circle().strokeBorder(isConnecting ? palette.accent : palette.textSecondary, lineWidth: 1.5))
                        .frame(width: 9, height: 9)
                        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                }
                .buttonStyle(.plain)
                .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                .offset(x: WorkspaceModel.nodeWidth - 5, y: WorkspaceModel.nodeHeight / 2 - 12)
                .help("Connect from this step")
                .accessibilityLabel("Connect from \(node.title)")
            }
        }
    }

    private var inputPorts: some View {
        Group {
            if node.kind.mayHaveIncomingConnections {
                if hasSecondInput {
                    inputPort(index: 0, connected: primaryInputConnected,
                              offsetY: WorkspaceModel.nodeHeight / 3 - 12)
                    inputPort(index: 1, connected: secondInputConnected,
                              offsetY: 2 * WorkspaceModel.nodeHeight / 3 - 12)
                } else {
                    inputPort(index: 0, connected: primaryInputConnected, offsetY: WorkspaceModel.nodeHeight / 2 - 12)
                }
            }
        }
    }

    private func inputPort(index: Int, connected: Bool, offsetY: CGFloat) -> some View {
        Button {
            if let source = pendingSource {
                _ = onFinishConnection(source)
            }
        } label: {
            Circle()
                .fill(palette.surface)
                .overlay(Circle().strokeBorder(
                    isConnectTarget ? palette.accent : palette.textSecondary,
                    style: StrokeStyle(lineWidth: 1.5, dash: connected ? [] : [2, 2])
                ))
                .frame(width: 9, height: 9)
                .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
        }
        .buttonStyle(.plain)
        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
        .overlay(alignment: .leading) {
            if hasSecondInput {
                Text(index == 0 ? "L" : "2")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
                    .offset(x: -9)
                    .accessibilityHidden(true)
            }
        }
        .offset(x: -5, y: offsetY)
        .help(index == 0 ? "Left input (connect the left side here)" : "Second input (connect the right side here)")
        .accessibilityLabel(index == 0 ? "Left input" : "Second input")
        .accessibilityHint(isConnectTarget ? "Click to connect the pending step here" : "")
    }

    private var accessibilityLabel: String {
        let kind = style.label
        let statusText = statusStyle.label
        var label = "\(node.title), \(kind), \(statusText)"
        if let counts { label += ", \(counts)" }
        if isDisabled { label += ", disabled, bypassed" }
        return label
    }
}

// MARK: - Accessibility identifiers

public enum WX {
    public static let root = "ws.root"
    public static let toolbar = "ws.toolbar"
    public static let canvas = "ws.canvas"
    public static let sidebar = "ws.sidebar"
    public static let inspector = "ws.inspector"
    public static let addData = "ws.addData"
    public static let addStep = "ws.addStep"
    public static let run = "ws.run"
    public static let cancel = "ws.cancel"
    public static let export = "ws.export"
    public static let undo = "ws.undo"
    public static let redo = "ws.redo"
    public static let projectMenu = "ws.projectMenu"
    public static let projectTitle = "ws.projectTitle"
    public static let saveStatus = "ws.saveStatus"
    public static let recoveryBanner = "ws.recoveryBanner"
    public static let recoverAction = "ws.recoverAction"
    public static let discardRecoveryAction = "ws.discardRecoveryAction"
    public static let sourceBanner = "ws.sourceBanner"
    public static let autosaveBanner = "ws.autosaveBanner"
    // P5 join kinds (TASK-P5-007).
    public static let joinKind = "ws.join.kind"
    // P5 guided challenges (TASK-P5-006).
    public static let challengeEntry = "ws.challenge.entry"
    public static let challengePanel = "ws.challenge.panel"
    public static let challengePanelBody = "ws.challenge.body"
    public static let challengeTitle = "ws.challenge.title"
    public static let challengeStatus = "ws.challenge.status"
    public static let challengeCheck = "ws.challenge.check"
    public static let challengeCancelCheck = "ws.challenge.check.cancel"
    public static let challengeHints = "ws.challenge.hints"
    public static let challengeHintNext = "ws.challenge.hint.next"
    public static let challengeChange = "ws.challenge.change"
    public static let challengeReset = "ws.challenge.reset"
    public static let challengeCollapse = "ws.challenge.collapse"
    public static let challengeClose = "ws.challenge.close"
    public static let challengeNext = "ws.challenge.next"
    public static let challengeCheckAgain = "ws.challenge.checkAgain"
    public static let challengeFinish = "ws.challenge.finish"
    public static let challengeRetry = "ws.challenge.retry"
    public static let challengeChooseAnother = "ws.challenge.chooseAnother"
    public static let challengeCancelLoad = "ws.challenge.load.cancel"
    public static func challengeStart(_ id: String) -> String { "ws.challenge.start.\(id)" }
    public static func challengeCheckRow(_ id: String) -> String { "ws.challenge.check.row.\(id)" }
    // P5 learning layer (TASK-P5-004).
    public static let learnerMode = "ws.learning.toggle"
    public static let learn = "ws.learning.learn"
    public static let learningCard = "ws.learning.card"
    public static let learningCardToggle = "ws.learning.card.toggle"
    public static let learningCardDismiss = "ws.learning.card.dismiss"
    public static let learningLearnMore = "ws.learning.learnMore"
    public static let learnMoreSheet = "ws.learning.sheet"
    public static let learnMoreClose = "ws.learning.sheet.close"
    public static let qualityHint = "ws.learning.hint"
    public static let qualityHintDetails = "ws.learning.hint.details"
    public static let qualityHintDismiss = "ws.learning.hint.dismiss"
    public static let hintsChip = "ws.learning.hintsChip"
    public static let aggregateGroupList = "ws.aggregate.groupBy"
    public static let aggregateAddColumn = "ws.aggregate.addColumn"
    public static let aggregateAddMeasure = "ws.aggregate.addMeasure"
    public static let aggregateOutput = "ws.aggregate.output"
    public static let aggregateNullSemantics = "ws.aggregate.nullSemantics"
    public static let unpivotSearch = "ws.unpivot.search"
    public static let unpivotSelectAll = "ws.unpivot.selectAll"
    public static let unpivotClear = "ws.unpivot.clear"
    public static let unpivotColumnList = "ws.unpivot.columns"
    public static let unpivotKeptColumns = "ws.unpivot.kept"
    public static let unpivotName = "ws.unpivot.name"
    public static let unpivotValue = "ws.unpivot.value"
    public static let unpivotValueType = "ws.unpivot.valueType"
    public static let unpivotOutput = "ws.unpivot.output"
    public static func node(_ id: NodeID) -> String { "ws.node.\(id.uuidString)" }
    public static func outlineRow(_ id: NodeID) -> String { "ws.outline.\(id.uuidString)" }
    public static func aggregateGroupMoveUp(_ index: Int) -> String { "ws.aggregate.groupBy.up.\(index)" }
    public static func aggregateGroupMoveDown(_ index: Int) -> String { "ws.aggregate.groupBy.down.\(index)" }
    public static func aggregateGroupRemove(_ index: Int) -> String { "ws.aggregate.groupBy.remove.\(index)" }
    public static func aggregateMeasureFunction(_ index: Int) -> String { "ws.aggregate.measure.function.\(index)" }
    public static func aggregateMeasureColumn(_ index: Int) -> String { "ws.aggregate.measure.column.\(index)" }
    public static func aggregateMeasureRemove(_ index: Int) -> String { "ws.aggregate.measure.remove.\(index)" }
    public static func aggregateMeasureOutput(_ index: Int) -> String { "ws.aggregate.measure.output.\(index)" }
    public static func unpivotColumnRow(_ name: String) -> String { "ws.unpivot.column.\(name)" }
}
