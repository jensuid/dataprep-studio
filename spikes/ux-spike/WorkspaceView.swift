import SwiftUI

// MARK: - Demo data

struct DemoNode: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var kind: Kind
    var x: CGFloat
    var y: CGFloat
    var detail: String

    enum Kind: String, CaseIterable {
        case input = "Input", clean = "Clean", join = "Join", output = "Output"
        var color: Color {
            switch self {
            case .input: return .blue
            case .clean: return .orange
            case .join: return .purple
            case .output: return .green
            }
        }
        var symbol: String {
            switch self {
            case .input: return "square.and.arrow.down"
            case .clean: return "wand.and.stars"
            case .join: return "arrow.triangle.merge"
            case .output: return "square.and.arrow.up"
            }
        }
    }
}

struct DemoEdge: Identifiable, Hashable {
    let id = UUID()
    var from: UUID
    var to: UUID
}

struct DemoRow: Identifiable {
    let id: Int
    let name: String
    let amount: Double
    let city: String
}

// MARK: - Workspace layout (spec §3.1: toolbar / left / center / inspector)

struct WorkspaceView: View {
    @State private var nodes: [DemoNode] = [
        DemoNode(title: "orders.csv", kind: .input, x: 80, y: 120, detail: "100,000 rows × 20 cols"),
        DemoNode(title: "Trim totals", kind: .clean, x: 320, y: 60, detail: "string-cleanup · trim"),
        DemoNode(title: "Join customers", kind: .join, x: 560, y: 180, detail: "left join on id"),
        DemoNode(title: "Result", kind: .output, x: 800, y: 120, detail: "98,214 rows × 22 cols"),
    ]
    @State private var edges: [DemoEdge] = []
    @State private var selectedNode: DemoNode.ID?
    @State private var zoom: CGFloat = 1
    @State private var panOffset: CGSize = .zero
    @State private var pendingConnection: UUID?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            inspector
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Add Step") { }
                Spacer()
                Text("DataPrep Studio — UX Spike").font(.headline)
                Spacer()
                Button("Undo") { }
                Button("Export") { }
            }
        }
        .onAppear { rebuildEdges() }
    }

    private func rebuildEdges() {
        edges = [
            DemoEdge(from: nodes[0].id, to: nodes[1].id),
            DemoEdge(from: nodes[1].id, to: nodes[2].id),
            DemoEdge(from: nodes[2].id, to: nodes[3].id),
        ]
    }

    // MARK: sidebar

    private var sidebar: some View {
        List {
            Section("Data Sources") {
                Label("orders.csv", systemImage: "doc").font(.callout)
                Label("customers.csv", systemImage: "doc").font(.callout)
            }
            Section("Flow Steps") {
                ForEach(nodes) { node in
                    HStack {
                        Image(systemName: node.kind.symbol)
                            .foregroundColor(node.kind.color)
                        Text(node.title).font(.callout)
                        Spacer()
                        if selectedNode == node.id {
                            Image(systemName: "checkmark").font(.caption2)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { selectedNode = node.id }
                }
            }
        }
        .listStyle(.sidebar)
        .frame(width: 220)
    }

    // MARK: canvas — SwiftUI node views + Canvas edge layer (spec §9.5)

    private var canvas: some View {
        GeometryReader { geo in
            ZStack {
                Canvas { context, _ in
                    for edge in edges {
                        guard
                            let a = nodes.first(where: { $0.id == edge.from }),
                            let b = nodes.first(where: { $0.id == edge.to })
                        else { continue }
                        var path = Path()
                        let p0 = nodePort(a), p1 = nodePort(b)
                        path.move(to: p0)
                        let midX = (p0.x + p1.x) / 2
                        path.addCurve(
                            to: p1,
                            control1: CGPoint(x: midX, y: p0.y),
                            control2: CGPoint(x: midX, y: p1.y))
                        context.stroke(path, with: .color(.secondary), lineWidth: 2)
                    }
                }

                ForEach(nodes) { node in
                    NodeCard(node: node, isSelected: selectedNode == node.id,
                             isPendingSource: pendingConnection == node.id)
                        .position(CGPoint(x: node.x, y: node.y))
                        .onTapGesture {
                            if let pending = pendingConnection, pending != node.id {
                                edges.append(DemoEdge(from: pending, to: node.id))
                                pendingConnection = nil
                            } else {
                                selectedNode = node.id
                                pendingConnection = nil
                            }
                        }
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    if let i = nodes.firstIndex(where: { $0.id == node.id }) {
                                        nodes[i].x += value.translation.width / zoom
                                        nodes[i].y += value.translation.height / zoom
                                    }
                                })
                        .contextMenu {
                            Button("Start connection") { pendingConnection = node.id }
                            Button("Disable") { }
                            Button("Delete", role: .destructive) { }
                        }
                }
            }
            .scaleEffect(zoom)
            .offset(panOffset)
            .clipped()
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.4))
            .gesture(MagnificationGesture().onChanged { zoom = max(0.4, min(2.5, $0)) })
            .simultaneousGesture(
                DragGesture()
                    .onChanged { panOffset = CGSize(width: panOffset.width + $0.translation.width,
                                                    height: panOffset.height + $0.translation.height) })
            .overlay(alignment: .bottomTrailing) {
                HStack {
                    Button { zoom = max(0.4, zoom - 0.1) } label: { Image(systemName: "minus.magnifyingglass") }
                    Text("\(Int(zoom * 100))%").font(.caption.monospacedDigit()).frame(width: 44)
                    Button { zoom = min(2.5, zoom + 0.1) } label: { Image(systemName: "plus.magnifyingglass") }
                    Button("Fit") { zoom = 1; panOffset = .zero }
                }
                .padding(6)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding(8)
            }
            .overlay(alignment: .bottomLeading) {
                if pendingConnection != nil {
                    Text("Click a target node to connect…")
                        .font(.caption).padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .padding(8)
                }
            }
        }
    }

    private func nodePort(_ node: DemoNode) -> CGPoint {
        CGPoint(x: node.x + 70, y: node.y)
    }

    // MARK: inspector + preview (spec §3.4/§3.5)

    private var rows: [DemoRow] {
        (0..<500).map {
            DemoRow(id: $0, name: "row_\($0)", amount: Double($0) * 1.5,
                    city: ["Jakarta", "Bandung", "Surabaya"][$0 % 3])
        }
    }

    @State private var previewPage = 0

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 0) {
            let node = nodes.first { $0.id == selectedNode }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let node {
                        Text(node.title).font(.title3.bold())
                        Label(node.kind.rawValue, systemImage: node.kind.symbol)
                            .font(.callout).foregroundColor(node.kind.color)
                        Text(node.detail).font(.callout).foregroundColor(.secondary)

                        Divider()
                        Text("Configuration").font(.subheadline.bold())
                        LabeledContent("Operation") { Text(node.kind.rawValue) }
                        if node.kind == .clean {
                            LabeledContent("Mode") { Picker("", selection: .constant("trim")) {
                                Text("Trim").tag("trim"); Text("Uppercase").tag("upper")
                            }.labelsHidden().frame(width: 120) } }
                        if node.kind == .join {
                            LabeledContent("Join type") { Picker("", selection: .constant("left")) {
                                Text("Left").tag("left"); Text("Inner").tag("inner")
                            }.labelsHidden().frame(width: 120) } }
                        Divider()
                        Text("Preview").font(.subheadline.bold())
                        previewTable
                        HStack {
                            Button("◀") { previewPage = max(0, previewPage - 1) }
                            Text("Page \(previewPage + 1)").font(.caption.monospacedDigit())
                            Button("▶") { previewPage += 1 }
                        }
                    } else {
                        Text("Select a node").foregroundColor(.secondary)
                    }
                }
                .padding(12)
            }
        }
        .frame(width: 320)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // bounded page only — never render the full dataset (spec §3.5)
    private var previewTable: some View {
        Table(rows[previewPage * 20..<(previewPage + 1) * 20]) {
            TableColumn("id") { r in Text("\(r.id)").monospacedDigit() }
            TableColumn("name") { r in Text(r.name) }
            TableColumn("amount") { r in Text(r.amount, format: .number.precision(.fractionLength(2))).monospacedDigit() }
            TableColumn("city") { r in Text(r.city) }
        }
        .frame(height: 300)
    }
}

struct NodeCard: View {
    let node: DemoNode
    let isSelected: Bool
    let isPendingSource: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: node.kind.symbol).font(.callout)
                    .foregroundColor(node.kind.color)
                Text(node.title).font(.callout.bold()).lineLimit(1)
            }
            Text(node.detail).font(.caption2).foregroundColor(.secondary).lineLimit(1)
            HStack {
                Circle().fill(isPendingSource ? Color.orange : Color.secondary).frame(width: 8, height: 8)
                Spacer()
                Circle().fill(Color.secondary).frame(width: 8, height: 8)
            }
        }
        .padding(10)
        .frame(width: 150)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(0.15), radius: 2, y: 1))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? Color.accentColor : Color(nsColor: .separatorColor),
                              lineWidth: isSelected ? 2 : 1))
    }
}
