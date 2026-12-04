// DataPrep Studio — Explore (P2): export sheet (S5/S5a/S6).
//
// The default destination is a new file; the source is protected; replacing an
// existing file is a separate confirmation with initial focus on Cancel (A10).

import SwiftUI
import AppKit
import Domain
import DataEngine

public struct ExportSheetView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var draft: ExportDraft
    public let onClose: () -> Void
    /// Evidence-only focus-ring demo for the overwrite step (A2/A10).
    public let demoFocusRingEnabled: Bool
    @Environment(\.dismiss) private var dismiss

    @FocusState private var focus: ExportFocus?
    private enum ExportFocus: Hashable {
        case destination, choose, format, encoding, delimiter, null, header, cancel, export, replace, chooseAnother, showFinder, done
    }

    public init(draft: ExportDraft, demoFocusRingEnabled: Bool = false, onClose: @escaping () -> Void) {
        self.draft = draft
        self.demoFocusRingEnabled = demoFocusRingEnabled
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            DividerLine()
            if let artifact = draft.artifact {
                successPanel(artifact)
            } else if draft.awaitingOverwrite {
                overwritePanel
            } else {
                form
                DividerLine()
                footer
            }
        }
        .frame(width: DesignTokens.Sheet.exportSize.width, height: DesignTokens.Sheet.exportSize.height)
        .background(palette.surfaceElevated)
        .interactiveDismissDisabled()
        .onAppear {
            focus = .destination
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Space.s3) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Export data")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                Text("\(draft.context.name) · \(Formatters.count(draft.context.rowCount)) rows × \(draft.context.columnCount) columns")
                    .font(DesignTokens.font(.caption))
                    .monospacedDigit()
                    .foregroundColor(palette.textSecondary)
            }
            Spacer(minLength: DesignTokens.Space.s2)
            if draft.isPartial {
                StatusChip("partial dataset", kind: .warning, icon: "exclamationmark.triangle")
            } else {
                StatusChip("counts exact", kind: .success, icon: "checkmark")
            }
            if draft.isExporting {
                HStack(spacing: 4) {
                    ProgressView().controlSize(.mini)
                    Text("Exporting…")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
            }
        }
        .padding(.horizontal, DesignTokens.Space.s4)
        .frame(height: 52)
        .background(palette.surface)
        .accessibilityIdentifier(EX.exportSheet)
    }

    // MARK: - Form

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                if let message = draft.errorMessage {
                    InlineBanner(kind: .error, title: message.title, detail: message.detail) {
                        Button {
                            draft.dismissError()
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                        .accessibilityLabel("Dismiss export error")
                    }
                }
                destinationSection
                DividerLine()
                formatSection
                DividerLine()
                if draft.format == .json {
                    jsonValuesSection
                } else {
                    valuesSection
                }
                DividerLine()
                estimateSection
            }
            .padding(DesignTokens.Space.s3)
        }
        .background(palette.surfaceElevated)
    }

    private var destinationSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                SectionHeading("Destination")
                StatusChip("new file by default", kind: .muted)
            }
            HStack(spacing: DesignTokens.Space.s2) {
                FieldSurface {
                    TextField("Destination path", text: Binding(
                        get: { draft.destinationPath },
                        set: { newValue in
                            draft.destinationPath = newValue
                            draft.validate()
                        }
                    ))
                    .textFieldStyle(.plain)
                    .font(DesignTokens.font(.mono))
                }
                .focused($focus, equals: .destination)
                .accessibilityIdentifier(EX.exportDestination)
                .accessibilityLabel("Export destination path")

                Button("Choose…") { chooseDestination() }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .focused($focus, equals: .choose)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("Source:")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Text(draft.sourcePathDisplay)
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Text("— source files are never modified or overwritten.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if draft.destinationMatchesSource {
                InlineBanner(
                    kind: .error,
                    title: "You can’t overwrite the original source file.",
                    detail: "Choose a different destination. This check compares canonical paths, including symlinks and relative paths."
                ) {
                    Button("Use suggested name") { useSuggestedName() }
                        .buttonStyle(DSButtonStyle(kind: .secondary))
                }
                .accessibilityIdentifier(EX.exportValidate)
            } else if let error = draft.validationMessage {
                InlineBanner(kind: .error, title: "Invalid export settings", detail: error)
                    .accessibilityIdentifier(EX.exportValidate)
            }
        }
    }

    private var formatSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                SectionHeading("Format")
                // Addendum P5-J7: the segmented CSV·JSON selector replaces the
                // static CSV chip in the same section (not an extra element).
                Picker("", selection: Binding(
                    get: { draft.format },
                    set: { draft.setFormat($0) }
                )) {
                    Text(JSONCopy.exportFormatCSV).tag(ExportFormat.csv)
                    Text(JSONCopy.exportFormatJSON).tag(ExportFormat.json)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 148)
                .focused($focus, equals: .format)
                .accessibilityIdentifier(EX.exportFormat)
                .accessibilityLabel("Export format")
            }
            if draft.format == .json {
                Text(JSONCopy.exportFormatHintJSON)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                formatCSVFields
                Text("Delimiter and encoding inherit from the import; an explicit value overrides. Quote is the effective recorded character.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var formatCSVFields: some View {
        HStack(alignment: .top, spacing: DesignTokens.Space.s3) {
                FormRow(label: "Delimiter", hint: draft.config.delimiter == "\t" ? "Tab" : "from import") {
                    FieldSurface {
                        TextField(",", text: Binding(
                            get: { draft.delimiter == "\t" ? "\\t" : draft.delimiter },
                            set: { newValue in
                                draft.delimiter = newValue == "\\t" ? "\t" : String(newValue.prefix(1))
                                draft.validate()
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(DesignTokens.font(.mono))
                    }
                    .frame(width: 64)
                    .focused($focus, equals: .delimiter)
                    .accessibilityIdentifier(EX.exportDelimiter)
                }

                FormRow(label: "Encoding", hint: draft.encodingOverride == nil ? "inherited" : "override") {
                    Picker("", selection: Binding(
                        get: { draft.encodingOverride },
                        set: { draft.encodingOverride = $0; draft.validate() }
                    )) {
                        Text("Inherit (\(EncodingChoice.matching(draft.config.encoding).rawValue))")
                            .tag(Optional<EncodingChoice>.none)
                        ForEach(EncodingChoice.allCases) { choice in
                            Text(choice.rawValue).tag(Optional(choice))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .focused($focus, equals: .encoding)
                    .accessibilityIdentifier(EX.exportEncoding)
                }

                FormRow(label: "Quote character", hint: "effective") {
                    FieldSurface {
                        Text(String(draft.effectiveQuote))
                            .font(DesignTokens.font(.mono))
                            .foregroundColor(palette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(width: 56)
                    .accessibilityIdentifier(EX.exportQuote)
                    .accessibilityLabel("Quote character \(String(draft.effectiveQuote)), inherited from the import")
                }
            }
            Toggle(isOn: Binding(
                get: { draft.includeHeader },
                set: { draft.includeHeader = $0 }
            )) {
                Text("Include column names (header row)")
                    .font(DesignTokens.font(.body))
            }
            .toggleStyle(.checkbox)
            .focused($focus, equals: .header)
            .accessibilityIdentifier(EX.exportHeader)
    }

    /// JSON values block (JE-04): fixed DEC-BRIEF-22 semantics as copy — no
    /// options, no pickers.
    private var jsonValuesSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                SectionHeading("JSON values", badge: JSONCopy.exportValuesChip)
            }
            Text(JSONCopy.exportValuesLine)
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            KeyValueRow("Semantics", JSONCopy.exportValuesSemantics, mono: true)
                .accessibilityIdentifier(EX.exportJSONValues)
            Text(JSONCopy.exportValuesHint)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(JSONCopy.exportValuesHint2)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var valuesSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                SectionHeading("Values")
                StatusChip("round-trip", kind: .muted)
            }
            FormRow(
                label: "Null representation",
                hint: "Only recorded null tokens; the engine rejects anything else so the file re-imports."
            ) {
                Picker("", selection: Binding(
                    get: { draft.nullRepresentation },
                    set: { draft.nullRepresentation = $0; draft.validate() }
                )) {
                    ForEach(draft.nullOptions, id: \.value) { option in
                        Text(option.label).tag(option.value)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .focused($focus, equals: .null)
                .accessibilityIdentifier(EX.exportNull)
            }

            HStack(alignment: .top, spacing: DesignTokens.Space.s3) {
                FormRow(label: "Decimal / thousands", hint: "must differ from each other and the delimiter") {
                    HStack(spacing: DesignTokens.Space.s1) {
                        FieldSurface {
                            TextField(".", text: Binding(
                                get: { String(draft.decimalSeparator) },
                                set: { newValue in
                                    if let character = newValue.first, !character.isNewline {
                                        draft.decimalSeparator = character
                                        draft.validate()
                                    }
                                }
                            ))
                            .textFieldStyle(.plain)
                            .font(DesignTokens.font(.mono))
                        }
                        .frame(width: 44)
                        .accessibilityIdentifier(EX.exportDecimal)
                        FieldSurface {
                            TextField("—", text: Binding(
                                get: { draft.thousandsSeparator.map(String.init) ?? "" },
                                set: { newValue in
                                    if let character = newValue.first, !character.isNewline {
                                        draft.thousandsSeparator = character
                                    } else {
                                        draft.thousandsSeparator = nil
                                    }
                                    draft.validate()
                                }
                            ))
                            .textFieldStyle(.plain)
                            .font(DesignTokens.font(.mono))
                        }
                        .frame(width: 44)
                    }
                }
                FormRow(label: "Date format", hint: "inherited") {
                    Text(draft.effectiveDateLabel)
                        .font(DesignTokens.font(.mono))
                        .foregroundColor(palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .frame(height: DesignTokens.Control.height)
                        .background(RoundedRectangle(cornerRadius: 4).fill(palette.surfaceMuted))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.border))
                        .accessibilityIdentifier(EX.exportDate)
                }
            }
            Text("Locale \(draft.config.localeIdentifier ?? "en_US_POSIX") · decimal, thousands, delimiter and quote must all differ.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
    }

    private var estimateSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            SectionHeading("Estimate & warnings")
            HStack(spacing: DesignTokens.Space.s4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rows to export")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    Text(Formatters.count(draft.context.rowCount))
                        .font(DesignTokens.font(.mono))
                        .monospacedDigit()
                        .foregroundColor(palette.textPrimary)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Columns")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    Text("\(draft.context.columnCount)")
                        .font(DesignTokens.font(.mono))
                        .monospacedDigit()
                        .foregroundColor(palette.textPrimary)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Output size")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    Text("reported after write")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
                Spacer(minLength: 0)
            }
            if let partial = draft.partialWarning {
                InlineBanner(
                    kind: .warning,
                    title: partial,
                    detail: "The loaded rows are exported; the omitted rows are not in this dataset."
                )
            }
            if let warning = draft.warningLine {
                InlineBanner(
                    kind: .warning,
                    title: warning,
                    detail: "Only imported rows are exported. Review Diagnostics before export."
                )
            }
            if let note = draft.qualityNote {
                Text("Quality note: \(note)")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Text("New file by default · overwrite asks first · source protected")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Spacer(minLength: DesignTokens.Space.s2)
            Button("Cancel") {
                onClose()
                dismiss()
            }
            .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
            .keyboardShortcut(.cancelAction)
            .focused($focus, equals: .cancel)
            .disabled(draft.isExporting)
            Button {
                Task { await draft.export() }
            } label: {
                HStack(spacing: DesignTokens.Space.s1) {
                    if draft.isExporting { ProgressView().controlSize(.mini) }
                    Text(draft.isExporting ? "Exporting…" : (draft.format == .json ? "Export JSON" : "Export CSV"))
                }
            }
            .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
            .disabled(!draft.canExport)
            .focused($focus, equals: .export)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier(EX.exportPrimary)
            .accessibilityLabel(A11y.exportPrimaryLabel(format: draft.format, rows: draft.context.rowCount, columns: draft.context.columnCount))
        }
        .padding(.horizontal, DesignTokens.Space.s4)
        .frame(height: 52)
        .background(palette.surfaceMuted)
    }

    // MARK: - Overwrite confirmation (S5a)

    private var overwritePanel: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Replace existing file?")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                Spacer()
            }
            InlineBanner(
                kind: .warning,
                title: "\(draft.destinationFileName) already exists.",
                detail: "\(Formatters.displayPath(draft.destinationPath))\(existingDetail)"
            )
            Text("Replacing the file cannot be undone. Original source files are never modified or overwritten.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 4) {
                KeyValueRow("Write to", draft.destinationFileName)
                KeyValueRow("Rows", Formatters.count(draft.context.rowCount), mono: true)
                KeyValueRow("Columns", "\(draft.context.columnCount)", mono: true)
                KeyValueRow("Existing file", "will be replaced")
            }
            .padding(DesignTokens.Space.s3)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))

            Text("This step appears only after the engine reports that the destination exists.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)

            Spacer(minLength: 0)

            HStack(spacing: DesignTokens.Space.s2) {
                Spacer(minLength: 0)
                Button("Cancel") {
                    draft.dismissOverwrite()
                    focus = .destination
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
                .focused($focus, equals: .cancel)
                .keyboardShortcut(.cancelAction)
                .focusRing(palette, isActive: demoFocusRingEnabled || focus == .cancel)
                .accessibilityIdentifier(EX.exportOverwriteConfirm + "-CANCEL")

                Button("Choose another name…") {
                    draft.dismissOverwrite()
                    chooseDestination()
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))

                Button {
                    Task { await draft.confirmReplace() }
                } label: {
                    HStack(spacing: DesignTokens.Space.s1) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Replace file")
                    }
                }
                .buttonStyle(DSButtonStyle(kind: .destructive, height: DesignTokens.Control.sheetActionHeight))
                .disabled(draft.isExporting)
                .focused($focus, equals: .replace)
                .accessibilityIdentifier(EX.exportReplace)
                .accessibilityLabel("Replace file, destructive")
            }
            .padding(.top, DesignTokens.Space.s2)
        }
        .padding(DesignTokens.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.surfaceElevated)
        .onAppear {
            // A10: initial focus is Cancel, not Replace.
            focus = .cancel
            AccessibilityAnnouncer.announce("Replace existing file? Initial focus on Cancel.")
        }
    }

    private var existingDetail: String {
        guard let info = draft.existingFileInfo else { return "" }
        return " · \(Formatters.bytes(info.size)) · \(Formatters.relativeModified(info.modified))"
    }

    // MARK: - Success (S6)

    private func successPanel(_ artifact: ExportArtifact) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Export complete")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                StatusChip("written", kind: .success, icon: "checkmark")
                Spacer()
            }
            Text("\(Formatters.fileName(artifact.destination)) was exported.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textPrimary)
            Text(Formatters.displayPath(artifact.destination))
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textSecondary)
                .lineLimit(2)

            VStack(spacing: 4) {
                KeyValueRow("Rows", Formatters.count(artifact.rowCount), mono: true)
                KeyValueRow("Columns", "\(artifact.columnCount)", mono: true)
                KeyValueRow("File size", Formatters.bytes(artifact.byteCount), mono: true)
                KeyValueRow(
                    draft.format == .json ? "Encoding" : "Delimiter / encoding / quote",
                    draft.format == .json
                        ? "UTF-8 (JSON)"
                        : "\(draft.delimiter == "\t" ? "Tab" : draft.delimiter) / \(draft.effectiveEncoding.rawValue) / \(String(draft.effectiveQuote))",
                    mono: true
                )
                KeyValueRow("Source", "unchanged ✓")
            }
            .padding(DesignTokens.Space.s3)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))

            if let partial = draft.partialWarning {
                InlineBanner(kind: .warning, title: "Exported from a partial dataset", detail: partial)
            }
            if let warning = draft.warningLine {
                InlineBanner(
                    kind: .warning,
                    title: "Exported with unresolved warnings",
                    detail: warning
                )
            }

            Text("File size is reported by the engine after the file is written. The source is unchanged.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)

            Spacer(minLength: 0)

            HStack(spacing: DesignTokens.Space.s2) {
                Spacer(minLength: 0)
                Button("Show in Finder") { draft.revealInFinder() }
                    .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
                    .focused($focus, equals: .showFinder)
                    .accessibilityIdentifier(EX.exportShow)
                Button("Export another…") { draft.resetForAnotherExport() }
                    .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
                Button("Done") {
                    onClose()
                    dismiss()
                }
                .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
                .keyboardShortcut(.defaultAction)
                .focused($focus, equals: .done)
                .accessibilityIdentifier(EX.exportSuccess)
            }
            .padding(.top, DesignTokens.Space.s2)
        }
        .padding(DesignTokens.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.surfaceElevated)
        .onAppear {
            accessibilityAnnounce("Export complete. \(Formatters.count(artifact.rowCount)) rows, \(Formatters.bytes(artifact.byteCount)). Source unchanged.")
            focus = .showFinder
        }
    }

    // MARK: - Actions

    private func chooseDestination() {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = draft.destinationFileName
        panel.message = "The original source file is protected and can’t be overwritten."
        panel.isExtensionHidden = false
        if panel.runModal() == .OK, let url = panel.url {
            draft.setDestination(url)
            focus = .export
        }
    }

    private func useSuggestedName() {
        let base = (draft.context.name as NSString).deletingPathExtension
        let folder = draft.destinationURL.deletingLastPathComponent()
        let extension_ = draft.format == .json ? "json" : "csv"
        draft.setDestination(folder.appendingPathComponent("\(base)_clean.\(extension_)"))
        focus = .export
    }

    private func accessibilityAnnounce(_ text: String) {
        AccessibilityAnnouncer.announce(text)
    }
}
