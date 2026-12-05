// DataPrep Studio — Workspace (P3): operation-specific configuration forms.
//
// Every control edits `model.draft` (staged). The form never calls the engine;
// Preview/Apply/Revert live in the inspector footer (spec §3.4).

import SwiftUI
import Domain
import DataEngine
import Execution
import ExploreUI

public struct OperationEditorView: View {
    @ObservedObject var model: WorkspaceModel
    public let node: FlowNode
    @Environment(\.palette) private var palette
    @State private var nullSemanticsOpen = false
    @State private var columnSearch = ""
    @FocusState private var focusedJoinKind: JoinKind?

    public init(model: WorkspaceModel, node: FlowNode) {
        self.model = model
        self.node = node
    }

    private var schema: [ColumnSpec] { model.draftLeftSchema }
    private var rightSchema: [ColumnSpec]? { model.draftRightSchema }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            if node.kind != .aggregate && node.kind != .unpivot {
                SectionHeading("Required")
            }
            switch node.kind {
            case .filter: filterForm
            case .selectColumns: selectForm
            case .stringCleanup: cleanupForm
            case .nullHandling: nullForm
            case .dedupe: dedupeForm
            case .typeConversion: typeForm
            case .splitColumn: splitForm
            case .join: joinForm
            case .union: unionForm
            case .aggregate: aggregateForm
            case .unpivot: unpivotForm
            case .pivot: EmptyView() // engine-only in P6; design addendum pending
            case .calculatedField: EmptyView() // engine-only in P6; editing UI pending
            case .input, .output: EmptyView()
            }
            advanced
        }
        .onChange(of: node.id) { _ in
            columnSearch = ""
            nullSemanticsOpen = false
        }
    }

    // MARK: - Filter

    private var filterForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            WSColumnPicker(label: "Column", columns: schema, selection: $model.draft.column)
            HStack(spacing: DesignTokens.Space.s2) {
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Operator")
                    Picker("", selection: $model.draft.filterOperator) {
                        ForEach(FilterOperator.allCases, id: \.self) { op in
                            Text(op.displayName).tag(op)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(height: DesignTokens.Control.height)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if model.draft.filterOperator.requiresValue {
                    VStack(alignment: .leading, spacing: 3) {
                        FieldLabel("Value")
                        WSTextField(text: $model.draft.value, placeholder: "Value")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Text("NULL is never equal to NULL. Empty string \"\" is not NULL.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
    }

    // MARK: - Select columns

    private var selectForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            VStack(alignment: .leading, spacing: 3) {
                FieldLabel("Mode")
                Picker("", selection: $model.draft.columnMode) {
                    ForEach(ColumnSelectionMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(height: DesignTokens.Control.height)
            }
            Text(model.draft.columnMode == .keep
                 ? "Columns checked below continue downstream, in source order."
                 : "Columns checked below are removed; the rest continue in source order.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            columnToggleList(selection: $model.draft.selectedColumns, columns: schema)
        }
    }

    // MARK: - String cleanup

    private var cleanupForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            WSColumnPicker(label: "Column", columns: schema, selection: $model.draft.column)
            FieldLabel("Cleanups (applied in this order)")
            VStack(alignment: .leading, spacing: 3) {
                ForEach(CleanupMode.allCases, id: \.self) { mode in
                    Toggle(isOn: binding(for: mode, in: $model.draft.cleanupModes)) {
                        Text(modeLabel(mode))
                            .font(DesignTokens.font(.body))
                            .foregroundColor(palette.textPrimary)
                    }
                    .toggleStyle(.checkbox)
                    .frame(minHeight: DesignTokens.Control.minHitTarget)
                }
            }
        }
    }

    private func modeLabel(_ mode: CleanupMode) -> String {
        switch mode {
        case .trim: return "Trim leading/trailing whitespace"
        case .collapseWhitespace: return "Collapse repeated whitespace"
        case .uppercase: return "Uppercase"
        case .lowercase: return "Lowercase"
        case .titleCase: return "Title Case"
        }
    }

    // MARK: - Null handling

    private var nullForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            WSColumnPicker(label: "Column", columns: schema, selection: $model.draft.column)
            VStack(alignment: .leading, spacing: 3) {
                FieldLabel("Policy")
                Picker("", selection: $model.draft.nullMode) {
                    ForEach(NullHandlingMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(height: DesignTokens.Control.height)
            }
            if model.draft.nullMode == .replace {
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Replacement value")
                    WSTextField(text: $model.draft.replacementValue, placeholder: "e.g. 0 or unknown")
                    Text("The value is parsed as the column's existing type. An invalid value is an error, not a silent write.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Dedupe

    private var dedupeForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Toggle(isOn: $model.draft.dedupeAllColumns) {
                Text("Compare all columns")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
            }
            .toggleStyle(.checkbox)
            if !model.draft.dedupeAllColumns {
                FieldLabel("Key columns")
                columnToggleList(selection: $model.draft.keyColumns, columns: schema)
            }
            VStack(alignment: .leading, spacing: 3) {
                FieldLabel("Keep")
                Picker("", selection: $model.draft.keep) {
                    Text("First occurrence").tag(KeepStrategy.first)
                    Text("Last occurrence").tag(KeepStrategy.last)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(height: DesignTokens.Control.height)
            }
            Text("NULL keys compare equal to NULL keys for deduplication. Row order stays deterministic.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Type conversion

    private var typeForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            WSColumnPicker(label: "Column", columns: schema, selection: $model.draft.column)
            HStack(spacing: DesignTokens.Space.s2) {
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Target type")
                    Picker("", selection: $model.draft.targetType) {
                        ForEach(ColumnType.allCases, id: \.self) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(height: DesignTokens.Control.height)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Invalid values")
                    Picker("", selection: $model.draft.invalidPolicy) {
                        Text("Convert to NULL").tag(InvalidValuePolicy.convertToNull)
                        Text("Keep original").tag(InvalidValuePolicy.keepOriginal)
                        Text("Reject step").tag(InvalidValuePolicy.rejectOperation)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(height: DesignTokens.Control.height)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if model.draft.targetType == .date || model.draft.targetType == .datetime {
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Date format (optional)")
                    WSTextField(text: $model.draft.dateFormat, placeholder: "yyyy-MM-dd")
                    Text("Empty means ISO 8601 or yyyy-MM-dd, parsed in UTC.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
            }
        }
    }

    // MARK: - Split

    private var splitForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            WSColumnPicker(label: "Column", columns: schema, selection: $model.draft.column)
            VStack(alignment: .leading, spacing: 3) {
                FieldLabel("Delimiter")
                WSTextField(text: $model.draft.delimiter, placeholder: ",")
            }
            VStack(alignment: .leading, spacing: 3) {
                FieldLabel("Output column names (comma separated)")
                WSTextField(text: $model.draft.outputNames, placeholder: "first, last")
                Text("Missing segments become NULL. Extra segments are dropped with a warning.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Join

    private var joinForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            VStack(alignment: .leading, spacing: 3) {
                FieldLabel("Join type")
                // FROZEN P5-A5: segmented Inner / Left / Right / Full. Inner and
                // Left keep their exact label, copy and stats; the two new
                // options only add copy/diagnostics for right/full.
                //
                // HANG-1 candidate: a custom button group replaces
                // `Picker(.segmented)` (NSSegmentedControl) in the live
                // inspector. It keeps the same 24 pt segmented look, exposes a
                // full accessible name per option ("Inner join" … "Full outer
                // join"), and supports ←/→ from the focused option.
                joinKindSelector
            }
            Text("Ports: top-left L = left input · bottom-left 2 = second input · right = output.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let copy = joinKindCopy {
                VStack(alignment: .leading, spacing: 2) {
                    Text(copy.semantics)
                    Text(copy.nullability)
                }
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            secondInputPicker
            if let rightSchema {
                SectionHeading("Keys")
                ForEach(model.draft.joinKeys.indices, id: \.self) { index in
                    HStack(spacing: 4) {
                        Picker("", selection: $model.draft.joinKeys[index].leftColumn) {
                            ForEach(schema, id: \.name) { column in
                                Text(column.name).tag(column.name)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        Text("=").font(DesignTokens.font(.mono)).foregroundColor(palette.textSecondary)
                        Picker("", selection: $model.draft.joinKeys[index].rightColumn) {
                            ForEach(rightSchema, id: \.name) { column in
                                Text(column.name).tag(column.name)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        Button {
                            model.updateDraft { $0.joinKeys.remove(at: index) }
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 11))
                                .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove key pair")
                    }
                }
                Button("Add key pair") {
                    let left = schema.first?.name ?? ""
                    let right = rightSchema.first?.name ?? ""
                    model.updateDraft { $0.joinKeys.append(JoinKeyPair(leftColumn: left, rightColumn: right)) }
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                .disabled(schema.isEmpty || rightSchema.isEmpty)
            } else {
                InlineBanner(kind: .warning, title: "Needs 2 inputs",
                             detail: "Connect a second input to the right port, or pick it above.")
            }
            Text(model.draft.joinKind == .right || model.draft.joinKind == .full
                 ? "NULL keys never match. A NULL key row is kept as unmatched on its side."
                 : "NULL keys never match. Right key columns are omitted when the left has the same name; other collisions get _right.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var joinKindSelector: some View {
        HStack(spacing: 0) {
            ForEach(JoinKind.allCases, id: \.self) { kind in
                let selected = model.draft.joinKind == kind
                Button {
                    model.updateDraft { $0.joinKind = kind }
                    focusedJoinKind = kind
                } label: {
                    Text(joinKindShortLabel(kind))
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(selected ? palette.textPrimary : palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: DesignTokens.Control.minHitTarget)
                        .background(selected ? palette.accentMuted : palette.surface)
                        .overlay(alignment: .trailing) {
                            if kind != JoinKind.allCases.last {
                                Rectangle().fill(palette.border).frame(width: 1)
                            }
                        }
                }
                .buttonStyle(.plain)
                .focused($focusedJoinKind, equals: kind)
                .accessibilityLabel(joinKindAccessibilityLabel(kind))
                .accessibilityValue(selected ? "selected" : "")
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .onMoveCommand { direction in
                    guard direction == .left || direction == .right else { return }
                    let all = JoinKind.allCases
                    guard let index = all.firstIndex(of: kind) else { return }
                    let nextIndex = direction == .left
                        ? max(0, index - 1)
                        : min(all.count - 1, index + 1)
                    let next = all[nextIndex]
                    model.updateDraft { $0.joinKind = next }
                    focusedJoinKind = next
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.control))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .strokeBorder(palette.border))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.joinKind)
        .accessibilityLabel("Join type")
        .accessibilityValue(joinKindAccessibilityValue)
    }

    private func joinKindShortLabel(_ kind: JoinKind) -> String {
        switch kind {
        case .inner: return "Inner"
        case .left: return "Left"
        case .right: return "Right"
        case .full: return "Full"
        }
    }

    private func joinKindAccessibilityLabel(_ kind: JoinKind) -> String {
        switch kind {
        case .inner: return "Inner join"
        case .left: return "Left join"
        case .right: return "Right join"
        case .full: return "Full outer join"
        }
    }

    private var joinKindAccessibilityValue: String {
        switch model.draft.joinKind {
        case .inner: return "Inner join"
        case .left: return "Left join"
        case .right: return "Right join"
        case .full: return "Full outer join"
        }
    }

    private var appliedJoinKind: JoinKind? {
        if case .join(let kind, _)? = node.operation { return kind }
        return nil
    }

    /// Exact counters for the copy only when the displayed result belongs to
    /// the draft kind and is not stale. Otherwise the copy stays generic — the
    /// addendum forbids hard-coding fixture numbers in the view.
    private var appliedJoinDiagnostics: JoinDiagnostics? {
        guard model.draft.joinKind == appliedJoinKind,
              let result = model.selectedResult,
              result.joinKind == model.draft.joinKind,
              !model.stale.contains(node.id)
        else { return nil }
        return result.joinDiagnostics
    }

    private var joinKindCopy: JoinKindCopy? {
        JoinKindCopy.make(kind: model.draft.joinKind,
                          diagnostics: appliedJoinDiagnostics)
    }

    private var secondInputPicker: some View {
        VStack(alignment: .leading, spacing: 3) {
            FieldLabel("Second input")
            let inputs = model.orderedInputs(of: node.id)
            if inputs.count >= 2, let second = inputs.dropFirst().first, let secondNode = model.graph.node(second) {
                HStack(spacing: 6) {
                    Text(secondNode.title)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                    Spacer()
                    Button("Disconnect") {
                        model.disconnect(source: second, target: node.id)
                    }
                    .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.height))
                }
            } else {
                Menu {
                    let candidates = model.outlineNodes.filter { candidate in
                        candidate.id != node.id
                            && candidate.kind.mayHaveIncomingConnections
                            && !model.graph.edges.contains { $0.source == candidate.id && $0.target == node.id }
                    }
                    if candidates.isEmpty {
                        Text("No available step")
                    } else {
                        ForEach(candidates) { candidate in
                            Button(candidate.title) {
                                _ = model.connect(source: candidate.id, target: node.id)
                            }
                        }
                    }
                } label: {
                    HStack {
                        Text("Choose a step…")
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 8))
                    }
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textSecondary)
                    .padding(.horizontal, 6)
                    .frame(height: DesignTokens.Control.height)
                    .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
                }
                .menuStyle(.borderlessButton)
            }
        }
    }

    // MARK: - Union

    private var unionForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            secondInputPicker
            Toggle(isOn: $model.draft.matchByNameExact) {
                Text("Match columns by exact name")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
            }
            .toggleStyle(.checkbox)
            .disabled(true)
            Text("MVP default is exact name matching. Missing columns become NULL; same-name columns with different types are an error.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("A _source column is added so each output row keeps its provenance (input_1, input_2, …).")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Aggregate (TASK-P5-005)

    private var aggregateForm: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                SectionHeading("Group by")
                Text("One row per unique combination. NULL is its own group.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                aggregateGroupList
                addGroupColumnMenu
            }

            VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                SectionHeading("Measures")
                Text("Computed for each group.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                ForEach(model.draft.measures.indices, id: \.self) { index in
                    aggregateMeasureRow(index)
                }
                Button("Add measure") {
                    model.updateDraft { draft in
                        draft.measures.append(nextMeasure(in: draft, schema: schema))
                    }
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                .disabled(schema.isEmpty)
                .accessibilityIdentifier(WX.aggregateAddMeasure)
            }

            aggregateOutputSection
            nullSemanticsDisclosure
        }
    }

    private var aggregateGroupList: some View {
        VStack(alignment: .leading, spacing: 2) {
            if model.draft.groupBy.isEmpty {
                Text("Choose at least one column to group by.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(model.draft.groupBy.enumerated()), id: \.offset) { index, name in
                    HStack(spacing: 4) {
                        Text(name)
                            .font(DesignTokens.font(.body))
                            .foregroundColor(palette.textPrimary)
                            .lineLimit(1)
                        Text(typeLabel(name))
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                        Spacer(minLength: 2)
                        Button {
                            moveGroupColumn(index, by: -1)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 10, weight: .medium))
                                .frame(width: DesignTokens.Control.minHitTarget,
                                       height: DesignTokens.Control.minHitTarget)
                        }
                        .buttonStyle(.plain)
                        .disabled(index == 0)
                        .help("Move this column up")
                        .accessibilityLabel("Move \(name) up")
                        .accessibilityIdentifier(WX.aggregateGroupMoveUp(index))
                        Button {
                            moveGroupColumn(index, by: 1)
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 10, weight: .medium))
                                .frame(width: DesignTokens.Control.minHitTarget,
                                       height: DesignTokens.Control.minHitTarget)
                        }
                        .buttonStyle(.plain)
                        .disabled(index == model.draft.groupBy.count - 1)
                        .help("Move this column down")
                        .accessibilityLabel("Move \(name) down")
                        .accessibilityIdentifier(WX.aggregateGroupMoveDown(index))
                        Button {
                            model.updateDraft { $0.groupBy.remove(at: index) }
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 11))
                                .frame(width: DesignTokens.Control.minHitTarget,
                                       height: DesignTokens.Control.minHitTarget)
                        }
                        .buttonStyle(.plain)
                        .help("Remove this column from Group by")
                        .accessibilityLabel("Remove \(name) from Group by")
                        .accessibilityIdentifier(WX.aggregateGroupRemove(index))
                    }
                    .frame(minHeight: 28)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Group by \(name), \(typeLabel(name)), position \(index + 1) of \(model.draft.groupBy.count).")
                }
            }
        }
        .overlay(alignment: .topLeading) {
            p5Marker(WX.aggregateGroupList,
                     label: "Group by columns, \(model.draft.groupBy.count) "
                        + "item\(model.draft.groupBy.count == 1 ? "" : "s")")
        }
    }

    private var addGroupColumnMenu: some View {
        let remaining = schema.filter { !model.draft.groupBy.contains($0.name) }
        return Menu {
            if remaining.isEmpty {
                Text("All input columns are already in Group by")
            } else {
                ForEach(remaining, id: \.name) { column in
                    Button("\(column.name) · \(column.type.rawValue)") {
                        model.updateDraft { $0.groupBy.append(column.name) }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 9, weight: .semibold))
                Text("Add column")
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 8))
            }
            .font(DesignTokens.font(.body))
            .foregroundColor(remaining.isEmpty ? palette.textTertiary : palette.textPrimary)
            .padding(.horizontal, 6)
            .frame(height: DesignTokens.Control.height)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                .fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                .strokeBorder(palette.border))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .disabled(remaining.isEmpty)
        .help("Add an input column to Group by")
        .accessibilityLabel("Add column to Group by")
        .accessibilityIdentifier(WX.aggregateAddColumn)
    }

    private func aggregateMeasureRow(_ index: Int) -> some View {
        let measure = model.draft.measures[index]
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Picker("", selection: measureFunctionBinding(index)) {
                    ForEach(AggregateFunction.allCases, id: \.self) { function in
                        Text(aggregateFunctionLabel(function)).tag(function)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Function for measure \(index + 1)")
                .accessibilityIdentifier(WX.aggregateMeasureFunction(index))
                if measure.function == .countStar {
                    Picker("", selection: Binding(get: { "" }, set: { _ in })) {
                        Text("All rows").tag("")
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .disabled(true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Column for measure \(index + 1): all rows")
                } else {
                    Picker("", selection: measureColumnBinding(index)) {
                        Text("Choose…").tag("")
                        ForEach(schema, id: \.name) { column in
                            Text(column.name).tag(column.name)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Column for measure \(index + 1)")
                    .accessibilityIdentifier(WX.aggregateMeasureColumn(index))
                }
                Button {
                    model.updateDraft { $0.measures.remove(at: index) }
                } label: {
                    Image(systemName: "minus.circle")
                        .font(.system(size: 11))
                        .frame(width: DesignTokens.Control.minHitTarget,
                               height: DesignTokens.Control.minHitTarget)
                }
                .buttonStyle(.plain)
                .help("Remove this measure")
                .accessibilityLabel("Remove measure \(index + 1)")
                .accessibilityIdentifier(WX.aggregateMeasureRemove(index))
            }
            Text("Output: \(aggregateOutputName(index))")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityLabel("Output column \(aggregateOutputName(index))")
                .accessibilityIdentifier(WX.aggregateMeasureOutput(index))
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .fill(palette.surfaceMuted))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .strokeBorder(palette.border))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Measure \(index + 1) of \(model.draft.measures.count): \(aggregateFunctionLabel(measure.function)). Output column \(aggregateOutputName(index)).")
    }

    private var aggregateOutputSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            SectionHeading("Output columns")
            if let plan = model.draft.aggregatePlan(schema: schema) {
                ForEach(plan.schema, id: \.name) { spec in
                    HStack(spacing: 6) {
                        Text(spec.name)
                            .font(DesignTokens.font(.mono))
                            .foregroundColor(palette.textPrimary)
                        Text(spec.type.rawValue)
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                        Spacer()
                        if plan.groupColumns.contains(where: { $0.name == spec.name }) {
                            Text("group")
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.textSecondary)
                        }
                    }
                    .frame(minHeight: 18)
                }
            } else {
                Text("Add a Group by column and a measure to preview output names.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.draft.aggregateNameNotes(schema: schema), id: \.self) { note in
                Text(note)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.accentText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .overlay(alignment: .topLeading) {
            p5Marker(WX.aggregateOutput,
                     label: "Output columns, \(aggregateOutputCount) items")
        }
    }

    private var nullSemanticsDisclosure: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            Button {
                nullSemanticsOpen.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: nullSemanticsOpen ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                    Text("How NULLs are counted")
                        .font(DesignTokens.font(.caption))
                    Spacer()
                }
                .foregroundColor(palette.textSecondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(minHeight: DesignTokens.Control.minHitTarget)
            .accessibilityLabel("How NULLs are counted")
            .accessibilityIdentifier(WX.aggregateNullSemantics)
            if nullSemanticsOpen {
                VStack(alignment: .leading, spacing: 3) {
                    nullSemanticsLine("count(*) counts every row in the group, including rows where the measure column is NULL.")
                    nullSemanticsLine("count(column) counts rows where the column is not NULL. An empty string \"\" counts.")
                    nullSemanticsLine("count distinct ignores NULL; \"\" is a value.")
                    nullSemanticsLine("sum, average, min and max ignore NULL. A group with no non-NULL values returns NULL, not 0.")
                    nullSemanticsLine("NULL is its own group key: (East, NULL) is not (NULL, paid).")
                }
            }
        }
    }

    private func nullSemanticsLine(_ text: String) -> some View {
        Text("• \(text)")
            .font(DesignTokens.font(.caption))
            .foregroundColor(palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Unpivot (TASK-P5-005)

    private var unpivotForm: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                    SectionHeading("Columns to rows")
                    Text("One row per kept row × selected column.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    WSTextField(text: $columnSearch, placeholder: "Search columns",
                                identifier: WX.unpivotSearch)
                        .accessibilityLabel("Search columns")
                    HStack(spacing: DesignTokens.Space.s2) {
                        Button("Select all") {
                            model.updateDraft { draft in
                                draft.selectedColumns = Set(schema.map(\.name))
                                draft.unpivotColumnOrder = schema.map(\.name)
                            }
                        }
                        .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.height))
                        .disabled(schema.isEmpty)
                        .accessibilityLabel("Select all columns")
                        .accessibilityIdentifier(WX.unpivotSelectAll)
                        Button("Clear") {
                            model.updateDraft { draft in
                                draft.selectedColumns.removeAll()
                                draft.unpivotColumnOrder.removeAll()
                            }
                        }
                        .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.height))
                        .disabled(model.draft.selectedColumns.isEmpty)
                        .accessibilityLabel("Clear column selection")
                        .accessibilityIdentifier(WX.unpivotClear)
                        Spacer()
                        Text("\(model.draft.selectedColumns.count) of \(schema.count) selected")
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                            .accessibilityLabel("\(model.draft.selectedColumns.count) of \(schema.count) columns selected")
                    }
                    unpivotColumnList
                    if model.draft.selectedColumns.isEmpty {
                        Text("Select at least one column to turn into rows.")
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                    }
                }

                keptColumnsSection
                nameValueSection
                valueTypeSection
                unpivotWarnings
                unpivotOutputSummary
                Color.clear.frame(height: 1).id(Self.unpivotBottomAnchor)
            }
            .onChange(of: model.draft.unpivotMixedTypes(schema: schema)) { mixed in
                // The mixed-type warning sits below the long column list; make
                // sure it is visible when the selection first becomes mixed
                // (a warning must never be hidden by a scroll position).
                guard !mixed.isEmpty else { return }
                DispatchQueue.main.async {
                    proxy.scrollTo(Self.unpivotBottomAnchor, anchor: .bottom)
                }
            }
        }
    }

    private static let unpivotBottomAnchor = "ws.unpivot.form.bottom"

    private var unpivotFilteredColumns: [ColumnSpec] {
        let query = columnSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return schema }
        return schema.filter {
            $0.name.lowercased().contains(query) || $0.type.rawValue.lowercased().contains(query)
        }
    }

    private var unpivotColumnList: some View {
        let columns = unpivotFilteredColumns
        let height = CGFloat(max(1, min(columns.count, 8))) * 28
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(columns, id: \.name) { column in
                    Toggle(isOn: unpivotBinding(column.name)) {
                        HStack(spacing: 6) {
                            Text(column.name)
                                .font(DesignTokens.font(.body))
                                .foregroundColor(palette.textPrimary)
                                .lineLimit(1)
                            Text(column.type.rawValue)
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.textSecondary)
                            Spacer(minLength: 0)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .frame(minHeight: 28)
                    .accessibilityLabel("Column \(column.name), \(column.type.rawValue), \(model.draft.selectedColumns.contains(column.name) ? "selected" : "not selected")")
                    .accessibilityIdentifier(WX.unpivotColumnRow(column.name))
                }
                if columns.isEmpty {
                    Text("No columns match the search.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .padding(.vertical, 4)
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .strokeBorder(palette.border))
        .overlay(alignment: .topLeading) {
            p5Marker(WX.unpivotColumnList,
                     label: "Columns to turn into rows, \(schema.count) items, \(model.draft.selectedColumns.count) selected")
        }
    }

    private var keptColumnsSection: some View {
        let kept = schema.filter { !model.draft.selectedColumns.contains($0.name) }
        return VStack(alignment: .leading, spacing: 3) {
            SectionHeading("Kept columns")
            Text("These stay as identifiers.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            if kept.isEmpty {
                Text("None — every column becomes a row.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(kept, id: \.name) { column in
                            Text(column.name)
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceMuted))
                                .overlay(Capsule().strokeBorder(palette.border))
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Kept columns, \(kept.count): \(kept.map(\.name).joined(separator: ", "))")
        .accessibilityIdentifier(WX.unpivotKeptColumns)
    }

    private var nameValueSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Name column")
                    WSTextField(text: $model.draft.nameColumn, placeholder: "name",
                                identifier: WX.unpivotName)
                        .accessibilityLabel("Name column")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    FieldLabel("Value column")
                    WSTextField(text: $model.draft.valueColumn, placeholder: "value",
                                identifier: WX.unpivotValue)
                        .accessibilityLabel("Value column")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(model.draft.unpivotNameNotes(schema: schema), id: \.self) { note in
                Text(note)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.accentText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var valueTypeSection: some View {
        let mixed = model.draft.unpivotMixedTypes(schema: schema)
        let value = unpivotValueTypeText
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                FieldLabel("Value type")
                Spacer()
                Text(value)
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textPrimary)
                    .accessibilityLabel("Value type: \(value)")
                    .accessibilityIdentifier(WX.unpivotValueType)
            }
            if mixed.isEmpty {
                Text("NULL stays NULL. An empty string \"\" stays an empty string.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var unpivotWarnings: some View {
        let mixed = model.draft.unpivotMixedTypes(schema: schema)
        let affected = model.draft.unpivotSelectedSpecs(schema: schema)
        return Group {
            if !mixed.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .top, spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(palette.warning)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Mixed types")
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.warningText)
                            Text("\(mixed.map(\.rawValue).joined(separator: " + ")). The value column will be stored as string so no value is lost.")
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                        .fill(palette.warning.opacity(0.12)))
                    Text("Affected columns: " + affected.map { "\($0.name) (\($0.type.rawValue))" }.joined(separator: ", "))
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityLabel("Warning: mixed types \(mixed.map(\.rawValue).joined(separator: " and ")). The value column will be stored as string.")
            }
        }
    }

    private var unpivotOutputSummary: some View {
        let selected = model.draft.selectedColumns.count
        let rows = model.draftInputRowCount
        let outputRows = rows.map { $0 * selected }
        let outputColumns = model.draft.unpivotPlan(schema: schema)?.schema.count
            ?? max(0, schema.count - selected + 2)
        return VStack(alignment: .leading, spacing: 2) {
            if let rows, let outputRows {
                let fromRows = "\(rows.formatted()) row\(rows == 1 ? "" : "s")"
                let toRows = "\(outputRows.formatted()) row\(outputRows == 1 ? "" : "s")"
                let columns = "\(outputColumns) column\(outputColumns == 1 ? "" : "s")"
                Text("\(fromRows) → \(toRows) · \(columns)")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textPrimary)
                    .accessibilityLabel("Output: \(rows) row\(rows == 1 ? "" : "s") become \(outputRows) row\(outputRows == 1 ? "" : "s"), \(outputColumns) column\(outputColumns == 1 ? "" : "s").")
                    .accessibilityIdentifier(WX.unpivotOutput)
            } else {
                Text("Run the upstream step to see the output row count.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .accessibilityIdentifier(WX.unpivotOutput)
            }
        }
    }

    private var unpivotValueTypeText: String {
        if let plan = model.draft.unpivotPlan(schema: schema) {
            return plan.valueColumn.type.rawValue
        }
        let types = model.draft.unpivotSelectedSpecs(schema: schema).map(\.type)
        guard let first = types.first else { return "—" }
        return Set(types).count > 1 ? ColumnType.string.rawValue : first.rawValue
    }

    // MARK: - Reshape helpers

    private func moveGroupColumn(_ index: Int, by offset: Int) {
        model.updateDraft { draft in
            let target = index + offset
            guard draft.groupBy.indices.contains(index),
                  draft.groupBy.indices.contains(target) else { return }
            draft.groupBy.swapAt(index, target)
        }
    }

    private func measureFunctionBinding(_ index: Int) -> Binding<AggregateFunction> {
        Binding(
            get: {
                model.draft.measures.indices.contains(index)
                    ? model.draft.measures[index].function : .countStar
            },
            set: { function in
                guard model.draft.measures.indices.contains(index) else { return }
                model.updateDraft { draft in
                    draft.measures[index].function = function
                    if function == .countStar { draft.measures[index].column = nil }
                }
            }
        )
    }

    private func measureColumnBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                guard model.draft.measures.indices.contains(index) else { return "" }
                return model.draft.measures[index].column ?? ""
            },
            set: { column in
                guard model.draft.measures.indices.contains(index) else { return }
                model.updateDraft { draft in
                    draft.measures[index].column = column.isEmpty ? nil : column
                }
            }
        )
    }

    private func nextMeasure(in draft: OperationDraft, schema: [ColumnSpec]) -> AggregateMeasure {
        let used = Set(draft.measures.map { "\($0.function.rawValue)\u{1F}\($0.column ?? "")" })
        func isUsed(_ function: AggregateFunction, _ column: String?) -> Bool {
            used.contains("\(function.rawValue)\u{1F}\(column ?? "")")
        }
        if !isUsed(.countStar, nil) { return AggregateMeasure(function: .countStar) }
        if let numeric = schema.first(where: { $0.type == .integer || $0.type == .decimal }),
           !isUsed(.sum, numeric.name) {
            return AggregateMeasure(function: .sum, column: numeric.name)
        }
        if let first = schema.first {
            for function in [AggregateFunction.min, .max, .count, .countDistinct] {
                if !isUsed(function, first.name) {
                    return AggregateMeasure(function: function, column: first.name)
                }
            }
        }
        return AggregateMeasure(function: .countStar)
    }

    private func aggregateFunctionLabel(_ function: AggregateFunction) -> String {
        switch function {
        case .countStar: return "Count rows (count(*))"
        case .count: return "Count values"
        case .countDistinct: return "Count distinct"
        case .sum: return "Sum"
        case .average: return "Average"
        case .min: return "Minimum"
        case .max: return "Maximum"
        }
    }

    private func aggregateOutputName(_ index: Int) -> String {
        if let plan = model.draft.aggregatePlan(schema: schema),
           plan.measureColumns.indices.contains(index) {
            return plan.measureColumns[index].spec.name
        }
        guard model.draft.measures.indices.contains(index) else { return "" }
        return AggregatePlan.baseName(for: model.draft.measures[index])
    }

    private var aggregateOutputCount: Int {
        model.draft.aggregatePlan(schema: schema)?.schema.count ?? 0
    }

    private func typeLabel(_ name: String) -> String {
        schema.first { $0.name == name }?.type.rawValue ?? "missing"
    }

    private func unpivotBinding(_ name: String) -> Binding<Bool> {
        Binding(
            get: { model.draft.selectedColumns.contains(name) },
            set: { isOn in
                model.updateDraft { draft in
                    if isOn {
                        draft.selectedColumns.insert(name)
                        if !draft.unpivotColumnOrder.contains(name) {
                            draft.unpivotColumnOrder.append(name)
                        }
                    } else {
                        draft.selectedColumns.remove(name)
                        draft.unpivotColumnOrder.removeAll { $0 == name }
                    }
                }
            }
        )
    }

    /// 1×1 accessibility marker: the same pattern the Workspace shell uses for
    /// region landmarks, so containers have a stable identifier in the AX tree
    /// without adding a visible element.
    private func p5Marker(_ identifier: String, label: String) -> some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }

    // MARK: - Advanced

    @State private var advancedOpen = false

    private var advanced: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Button {
                advancedOpen.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: advancedOpen ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                    Text("Advanced settings")
                        .font(DesignTokens.font(.caption))
                }
                .foregroundColor(palette.textSecondary)
            }
            .buttonStyle(.plain)
            if advancedOpen {
                Text(advancedCopy)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var advancedCopy: String {
        switch node.kind {
        case .filter:
            return "String comparisons are case-sensitive in this build. Numeric operators parse the value as a number; date operators accept ISO 8601 or yyyy-MM-dd."
        case .selectColumns:
            return "Column reordering is not available in this slice; the source order is preserved."
        case .stringCleanup:
            return "Cleanups are applied in the fixed order shown. NULL stays NULL."
        case .nullHandling:
            return "Replacing a numeric NULL uses the column's type; an unparseable replacement is an error."
        case .dedupe:
            return "The output order follows the kept occurrence (first or last) and stays deterministic."
        case .typeConversion:
            return "Conversion always starts from the current display value. Failed values follow the selected policy and are counted."
        case .splitColumn:
            return "Regex splitting is post-MVP. A missing segment becomes NULL; an empty segment stays an empty string."
        case .join:
            return "Inner and Left are the MVP join types. Output order is deterministic: left order, then matching right order."
        case .union:
            return "Provenance values are input_1, input_2, … in the order the inputs are connected."
        case .aggregate:
            return "Group order follows first appearance in the input; NULL Group By keys form one group. count(*) counts rows, count(column) ignores NULL, and sum/average/min/max return NULL when a group has no non-NULL value."
        case .unpivot:
            return "One output row per input row and selected column, in input order then configured column order. Unselected columns are kept, the name column records the source column, and mixed column types fall back to text with a warning."
        case .pivot:
            return "Pivot editing is not available in this build; the engine operation and schema v7 are implemented, the inspector UI is a separate design card."
        case .calculatedField:
            return "Calculated field editing is not available in this build; the engine operation, expression language and schema v8 are implemented, the inspector UI is a separate design card."
        case .input, .output:
            return ""
        }
    }

    // MARK: - Helpers

    private func columnToggleList(selection: Binding<Set<String>>, columns: [ColumnSpec]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(columns, id: \.name) { column in
                Toggle(isOn: binding(for: column.name, in: selection)) {
                    HStack(spacing: 4) {
                        Text(column.name)
                            .font(DesignTokens.font(.body))
                            .foregroundColor(palette.textPrimary)
                        Text(column.type.rawValue)
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                    }
                }
                .toggleStyle(.checkbox)
                .frame(minHeight: DesignTokens.Control.minHitTarget)
            }
        }
    }

    private func binding<T: Hashable>(for value: T, in set: Binding<Set<T>>) -> Binding<Bool> {
        Binding(
            get: { set.wrappedValue.contains(value) },
            set: { isOn in
                if isOn { set.wrappedValue.insert(value) } else { set.wrappedValue.remove(value) }
            }
        )
    }
}

// MARK: - Small controls

public struct WSColumnPicker: View {
    @Environment(\.palette) private var palette
    public let label: String
    public let columns: [ColumnSpec]
    @Binding public var selection: String

    public init(label: String, columns: [ColumnSpec], selection: Binding<String>) {
        self.label = label
        self.columns = columns
        self._selection = selection
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            FieldLabel(label)
            Picker("", selection: $selection) {
                Text("Choose…").tag("")
                ForEach(columns, id: \.name) { column in
                    Text("\(column.name) · \(column.type.rawValue)").tag(column.name)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(height: DesignTokens.Control.height)
            .accessibilityLabel(label)
        }
    }
}

public struct WSTextField: View {
    @Environment(\.palette) private var palette
    @Binding public var text: String
    public let placeholder: String
    public let identifier: String?

    public init(text: Binding<String>, placeholder: String, identifier: String? = nil) {
        self._text = text
        self.placeholder = placeholder
        self.identifier = identifier
    }

    public var body: some View {
        if let identifier {
            field.accessibilityIdentifier(identifier)
        } else {
            field
        }
    }

    private var field: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(DesignTokens.font(.body))
            .foregroundColor(palette.textPrimary)
            .padding(.horizontal, 6)
            .frame(height: DesignTokens.Control.height)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
    }
}

// MARK: - Join kind copy

/// Right/full copy deck. Extracted so the exact equations (and the many-to-many
/// fallback that must not invent a wrong equation) are unit-tested, not only
/// visible in a snapshot.
struct JoinKindCopy: Equatable {
    let semantics: String
    let nullability: String

    private static let allNullSentence =
        " All keys are NULL. NULL keys never match, so every row is unmatched on its side."

    static func make(kind: JoinKind, diagnostics: JoinDiagnostics?) -> JoinKindCopy? {
        switch kind {
        case .inner, .left:
            return nil
        case .right:
            guard let diagnostics else {
                return JoinKindCopy(
                    semantics: "Right join keeps every row from the right input. "
                        + "Right-only rows get NULL left columns.",
                    nullability: "Left columns become nullable."
                )
            }
            if diagnostics.leftRows == 0 {
                return JoinKindCopy(
                    semantics: "The left input has 0 rows. Every right row is kept with NULL left columns.",
                    nullability: "Left columns become nullable."
                )
            }
            var text = "Right join keeps every row from the right input. "
                + "\(diagnostics.unmatchedRightRows.formatted()) right-only rows get NULL left columns."
            if diagnostics.matchedLeftRows == 0 {
                text += allNullSentence
            }
            return JoinKindCopy(semantics: text, nullability: "Left columns become nullable.")

        case .full:
            guard let diagnostics else {
                return JoinKindCopy(
                    semantics: "Full outer join keeps every row from both inputs. "
                        + "Missing columns are NULL on either side.",
                    nullability: "Every output column becomes nullable."
                )
            }
            if diagnostics.leftRows == 0 && diagnostics.rightRows == 0 {
                return JoinKindCopy(semantics: "Both inputs have 0 rows. The output has 0 rows.",
                                    nullability: "Every output column becomes nullable.")
            }
            if diagnostics.leftRows == 0 || diagnostics.rightRows == 0 {
                return JoinKindCopy(
                    semantics: "One input has 0 rows. Every row from the other side is kept; missing columns are NULL.",
                    nullability: "Every output column becomes nullable."
                )
            }
            let matchedLeft = diagnostics.leftRows - diagnostics.unmatchedLeftRows
            var text = "Full outer join keeps every row from both inputs. "
            let sum = matchedLeft + diagnostics.unmatchedLeftRows + diagnostics.unmatchedRightRows
            if sum == diagnostics.outputRows {
                text += "\(matchedLeft.formatted()) matched + "
                    + "\(diagnostics.unmatchedLeftRows.formatted()) left-only + "
                    + "\(diagnostics.unmatchedRightRows.formatted()) right-only = "
                    + "\(diagnostics.outputRows.formatted()) rows."
            } else {
                // Many-to-many: matched pairs are not the same as matched left
                // rows, so the addendum forbids presenting the numeric equation.
                text += "Duplicate keys can expand the output beyond both inputs."
            }
            if diagnostics.matchedLeftRows == 0 {
                text += allNullSentence
            }
            return JoinKindCopy(semantics: text,
                                nullability: "Every output column becomes nullable.")
        }
    }
}
