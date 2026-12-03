// DataPrep Studio — Workspace (P3): operation-specific configuration forms.
//
// Every control edits `model.draft` (staged). The form never calls the engine;
// Preview/Apply/Revert live in the inspector footer (spec §3.4).

import SwiftUI
import Domain
import DataEngine
import ExploreUI

public struct OperationEditorView: View {
    @ObservedObject var model: WorkspaceModel
    public let node: FlowNode
    @Environment(\.palette) private var palette

    public init(model: WorkspaceModel, node: FlowNode) {
        self.model = model
        self.node = node
    }

    private var schema: [ColumnSpec] { model.draftLeftSchema }
    private var rightSchema: [ColumnSpec]? { model.draftRightSchema }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            SectionHeading("Required")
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
            case .aggregate: aggregateNotice
            case .unpivot: unpivotNotice
            case .input, .output: EmptyView()
            }
            advanced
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
                Picker("", selection: $model.draft.joinKind) {
                    Text("Inner").tag(JoinKind.inner)
                    Text("Left").tag(JoinKind.left)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(height: DesignTokens.Control.height)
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
            Text("NULL keys never match. Right key columns are omitted when the left has the same name; other collisions get _right.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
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

    // MARK: - Aggregate (engine-only placeholder)

    /// TASK-P5-001 is an engine card: the aggregate inspector is TASK-P5-005 and
    /// must wait for the P5 design freeze (C1). This notice keeps a v3 project
    /// containing an aggregate step usable (it runs) without pretending to edit
    /// a configuration this build cannot represent.
    private var aggregateNotice: some View {
        Text("Aggregate steps run in the engine. Their inspector arrives with the P5 UI slice after the design freeze; this build keeps the saved configuration unchanged.")
            .font(DesignTokens.font(.caption))
            .foregroundColor(palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// TASK-P5-002 is an engine card: same read-only placeholder rule as
    /// aggregate. A v4 project containing an unpivot step still runs.
    private var unpivotNotice: some View {
        Text("Unpivot steps run in the engine. Their inspector arrives with the P5 UI slice after the design freeze; this build keeps the saved configuration unchanged.")
            .font(DesignTokens.font(.caption))
            .foregroundColor(palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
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

    public init(text: Binding<String>, placeholder: String) {
        self._text = text
        self.placeholder = placeholder
    }

    public var body: some View {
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
