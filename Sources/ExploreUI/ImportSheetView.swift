// DataPrep Studio — Explore (P2): import sheet (S1/S1a/S2).
//
// §4.2 settings + honest preview: the draft handle is temporary, the report
// counts are shown with their invariant, and nothing enters the project until
// "Load full file" succeeds.

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Domain
import DataEngine

/// Section visibility per import format (addendum-json state-inventory §2).
/// The single source the JSON chrome test asserts; `ImportSheetView.form`
/// implements exactly this mapping — CSV-only sections are not rendered for
/// `.json` (not disabled, not collapsed), so they cannot receive focus.
enum ImportSheetSection: String, CaseIterable {
    case preflight, parsing, numbers, missing, malformed, structure, decoding, nullInfo, types

    static func visible(for format: ImportFileFormat) -> [ImportSheetSection] {
        switch format {
        case .json:
            return [.structure, .decoding, .nullInfo, .malformed, .types]
        case .csv, .tsv:
            return [.preflight, .parsing, .numbers, .missing, .malformed, .types]
        }
    }

    /// Sections that only exist for CSV/TSV (FROZEN W1/W2).
    static var csvOnly: [ImportSheetSection] { [.parsing, .numbers, .missing] }
}

public struct ImportSheetView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var draft: ImportDraft
    @Environment(\.dismiss) private var dismiss

    public let onFinished: (ResultHandle, ImportResult, URL) async throws -> Void
    public let onClose: () -> Void
    /// Evidence-only: draw the focus-ring contract on the initial focus target
    /// (offscreen snapshots cannot use the window's real key focus). In the app
    /// the same ring is driven by the real `@FocusState`.
    public let demoFocusRingEnabled: Bool
    /// Evidence-only: scroll the form to a named section for snapshots.
    public let demoScrollAnchor: String?

    @State private var showDiscardConfirm = false
    @State private var columnTypeEdits: [String: ColumnType] = [:]
    @FocusState private var focus: ImportFocusField?

    private enum ImportFocusField: Hashable {
        case chooseFile, delimiter, header, encoding, quote, escape, decimal, thousands, date, locale
        case nullTokens, emptyPolicy, malformed, preview, loadFull, cancel, error
    }

    public init(
        draft: ImportDraft,
        demoFocusRingEnabled: Bool = false,
        demoScrollAnchor: String? = nil,
        onFinished: @escaping (ResultHandle, ImportResult, URL) async throws -> Void,
        onClose: @escaping () -> Void
    ) {
        self.draft = draft
        self.demoFocusRingEnabled = demoFocusRingEnabled
        self.demoScrollAnchor = demoScrollAnchor
        self.onFinished = onFinished
        self.onClose = onClose
    }

    private var title: String {
        draft.sheetTitle
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            DividerLine()
            if let banner = draft.banner {
                InlineBanner(kind: .error, title: banner.title, detail: banner.detail) {
                    Button {
                        draft.dismissBanner()
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                    .accessibilityLabel("Dismiss import error")
                }
                .padding(.horizontal, DesignTokens.Space.s4)
                .padding(.top, DesignTokens.Space.s2)
                .focusable()
                .focused($focus, equals: .error)
                .accessibilityIdentifier(EX.importError)
            }
            HStack(spacing: 0) {
                form
                    .frame(width: 372)
                VerticalDivider()
                sample
                    .frame(maxWidth: .infinity)
            }
            DividerLine()
            footer
        }
        .frame(width: DesignTokens.Sheet.importSize.width, height: DesignTokens.Sheet.importSize.height)
        .background(palette.surfaceElevated)
        .interactiveDismissDisabled()
        .onAppear {
            draft.prepareIfNeeded()
            focus = .chooseFile
        }
        .onChange(of: draft.previewResult?.handle) { _ in
            // Focus returns to the sheet's primary action once a sample exists.
            focus = draft.previewResult == nil ? .chooseFile : .loadFull
        }
        .onChange(of: draft.banner?.title) { _ in
            // A3: blocking import errors move focus to the error summary.
            if draft.banner != nil { focus = .error }
        }
        .alert("Discard preview?", isPresented: $showDiscardConfirm) {
            Button("Discard", role: .destructive) {
                draft.cancelAndCleanup()
                onClose()
                dismiss()
            }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("The temporary preview dataset will be removed. The project is unchanged.")
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Space.s3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                Text(subtitle)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: DesignTokens.Space.s2)
            if let counts = draft.previewCountsLine {
                StatusChip(
                    counts,
                    kind: draft.previewIsPartial ? .warning : .neutral,
                    icon: draft.previewIsPartial ? "exclamationmark.triangle" : "checkmark"
                )
            }
            if draft.previewIsStale {
                StatusChip("settings changed", kind: .warning, icon: "arrow.clockwise")
            }
            if draft.banner != nil, draft.previewResult != nil {
                StatusChip("previous preview", kind: .muted)
            }
        }
        .padding(.horizontal, DesignTokens.Space.s4)
        .frame(height: 62)
        .background(palette.surface)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(EX.importSheet)
    }

    private var subtitle: String {
        if draft.isJSONFormat {
            if let info = draft.fileInfo, let result = draft.previewResult {
                return "\(info.name) · preview parsed with \(result.columnCount) columns, \(ImportConfigSummary(result.settings).encodingLabel)."
            }
            if let info = draft.fileInfo {
                return "\(info.name) · \(Formatters.bytes(info.sizeBytes)) · \(Formatters.relativeModified(info.modified)). Nothing is written until you load a dataset."
            }
            return JSONCopy.importSubtitleEmpty
        }
        if let info = draft.fileInfo, let result = draft.previewResult {
            return "\(info.name) · preview parsed with \(result.columnCount) columns, \(ImportConfigSummary(result.settings).delimiterLabel) delimiter, \(ImportConfigSummary(result.settings).encodingLabel)."
        }
        if let info = draft.fileInfo {
            return "\(info.name) · \(Formatters.bytes(info.sizeBytes)) · \(Formatters.relativeModified(info.modified)). Nothing is written until you load a dataset."
        }
        return "Choose a file, confirm how it is parsed, then preview before loading the full dataset."
    }

    // MARK: - Form (left)

    private var form: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
                    fileSection.id("form-top")
                    if draft.isJSONFormat {
                        structureSection
                        decodingSection.id("form-decoding")
                        nullInfoBanner
                        malformedSection.id("form-malformed")
                    } else {
                        preflightSection
                        parsingSection
                        numbersSection
                        missingSection.id("form-missing")
                        malformedSection.id("form-malformed")
                    }
                    VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                        typeSection
                    }
                    .id("form-types")
                }
                .padding(DesignTokens.Space.s3)
            }
            .onAppear {
                guard let anchor = demoScrollAnchor else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    proxy.scrollTo(anchor, anchor: .bottom)
                }
            }
        }
        .background(palette.surface)
        .accessibilityIdentifier(EX.importSheet + "-FORM")
    }

    private var fileSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            SectionHeading("File", badge: draft.isJSONFormat ? JSONCopy.importFileChip : nil)
            Button {
                chooseFile()
            } label: {
                HStack(spacing: DesignTokens.Space.s1) {
                    Image(systemName: "folder").font(.system(size: 10))
                    Text("Choose file…")
                }
            }
            .buttonStyle(DSButtonStyle(kind: .secondary))
            .focused($focus, equals: .chooseFile)
            .focusRing(palette, isActive: demoFocusRingEnabled || focus == .chooseFile)
            .accessibilityIdentifier(EX.importChoose)

            if let info = draft.fileInfo {
                HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4).fill(palette.surfaceMuted).frame(width: 26, height: 26)
                        Image(systemName: "doc.text")
                            .font(.system(size: 11))
                            .foregroundColor(palette.textSecondary)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.border))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(info.name)
                            .font(DesignTokens.font(.body))
                            .foregroundColor(palette.textPrimary)
                            .lineLimit(1)
                        Text("\(Formatters.bytes(info.sizeBytes)) · \(Formatters.relativeModified(info.modified))")
                            .font(DesignTokens.font(.caption))
                            .monospacedDigit()
                            .foregroundColor(palette.textSecondary)
                        Text(Formatters.displayPath(info.url.path))
                            .font(DesignTokens.font(.mono))
                            .foregroundColor(palette.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .padding(DesignTokens.Space.s2)
                .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surfaceMuted))
                .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))
            }

            if let fileError = draft.fileError {
                Text(fileError)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.errorText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("fingerprint: size + mtime. The source file is never modified; import settings are recorded with this dataset.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var preflightSection: some View {
        if let preflight = draft.preflight {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
                DividerLine()
                HStack(spacing: DesignTokens.Space.s1) {
                    Text("Estimate")
                        .font(DesignTokens.font(.section))
                        .foregroundColor(palette.textPrimary)
                    if draft.isPreflighting { ProgressView().controlSize(.mini) }
                }
                Text("\(Formatters.bytes(preflight.fileSizeBytes)) · estimated \(Formatters.count(preflight.estimatedRows)) rows × \(preflight.estimatedColumnCount)")
                    .font(DesignTokens.font(.mono))
                    .monospacedDigit()
                    .foregroundColor(palette.textPrimary)
                HStack(spacing: DesignTokens.Space.s2) {
                    StatusChip(
                        preflight.fitsBudget ? "fits budget" : "may not fit",
                        kind: preflight.fitsBudget ? .success : .warning,
                        icon: preflight.fitsBudget ? "checkmark" : "exclamationmark.triangle"
                    )
                    Text(Formatters.memory(preflight.estimatedResidentBytes))
                        .font(DesignTokens.font(.mono))
                        .foregroundColor(palette.textSecondary)
                }
                Text("Estimate, not a guarantee. Preview first is the safe default.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier(EX.importSniff)
        }
    }

    // MARK: JSON variant sections (addendum-json JI2–JI6; copy verbatim)

    /// Structure group: static copy only — `NestedValuePolicy` has a single
    /// case, so there is deliberately no picker/radio (no fake controls).
    private var structureSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            DividerLine()
            SectionHeading("Structure", badge: JSONCopy.structureChip)
                .accessibilityIdentifier(EX.importStructure)
            VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(JSONCopy.structureTopLevel)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(JSONCopy.structureTopLevelHint)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(JSONCopy.structureNested)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(JSONCopy.structureNestedHint)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            InlineBanner(kind: .info, title: JSONCopy.structureKeyOrderBanner)
        }
    }

    /// Decoding group (JSON only): the FROZEN fields that still apply, in one
    /// group. CSV/TSV keep the FROZEN groups (Encoding inside Parsing; dates
    /// inside Numbers & dates) — no duplicated fields.
    private var decodingSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            DividerLine()
            SectionHeading("Decoding", badge: JSONCopy.decodingChip)
                .accessibilityIdentifier(EX.importDecoding)
            encodingPickerRow(hint: JSONCopy.encodingHint)
            datePickerRow
            localeRow
            Text(JSONCopy.datesHint)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Missing values replacement (JI3): a standing info banner explains why
    /// the CSV-only fields are absent instead of hiding them silently.
    private var nullInfoBanner: some View {
        InlineBanner(kind: .info, title: JSONCopy.nullInfoBanner)
            .accessibilityIdentifier(EX.importJSONNullInfo)
    }

    private var parsingSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            DividerLine()
            HStack(spacing: DesignTokens.Space.s1) {
                SectionHeading("Parsing")
                Text("required").font(DesignTokens.font(.caption)).foregroundColor(palette.textSecondary)
            }
            FormRow(
                label: "Delimiter",
                required: true,
                hint: "CSV defaults to comma; TSV defaults to Tab. Choose the character this file actually uses.",
                error: draft.fieldError(.delimiter)
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 3) {
                        ForEach(DelimiterChoice.allCases) { choice in
                            delimiterButton(choice)
                        }
                    }
                    if draft.usesCustomDelimiter {
                        FieldSurface {
                            TextField("Other delimiter", text: Binding(
                                get: { draft.config.delimiter },
                                set: { draft.setCustomDelimiter($0) }
                            ))
                            .textFieldStyle(.plain)
                            .font(DesignTokens.font(.mono))
                        }
                        .frame(width: 90)
                    }
                }
            }
            .accessibilityIdentifier(EX.importDelimiter)

            Toggle(isOn: Binding(
                get: { draft.config.hasHeader },
                set: { newValue in
                    guard newValue != draft.config.hasHeader else { return }
                    draft.config.hasHeader = newValue
                    draft.configChanged()
                }
            )) {
                Text("Header row")
                    .font(DesignTokens.font(.body))
            }
            .toggleStyle(.checkbox)
            .accessibilityIdentifier(EX.importHeader)
            .help("First row contains column names")

            FormRow(label: "Encoding", error: draft.fieldError(.encoding)) {
                encodingPicker
            }
            .accessibilityIdentifier(EX.importEncoding)

            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                FormRow(label: "Quote character", error: draft.fieldError(.quote)) {
                    FieldSurface {
                        TextField("\"", text: Binding(
                            get: { String(draft.config.quoteCharacter) },
                            set: { newValue in
                                guard let character = newValue.first,
                                      !character.isNewline,
                                      character != draft.config.quoteCharacter else { return }
                                draft.config.quoteCharacter = character
                                draft.configChanged()
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(DesignTokens.font(.mono))
                    }
                    .frame(width: 44)
                }
                .accessibilityIdentifier(EX.importQuote)

                FormRow(label: "Escape", error: draft.fieldError(.escape)) {
                    Picker("", selection: Binding(
                        get: { draft.escapeChoice },
                        set: { draft.setEscapeChoice($0) }
                    )) {
                        ForEach(EscapeChoice.allCases) { choice in
                            Text(choice.rawValue).tag(choice)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .accessibilityIdentifier(EX.importEscape)
                }
            }
        }
    }

    private func delimiterButton(_ choice: DelimiterChoice) -> some View {
        let active = choice == .other ? draft.usesCustomDelimiter : (draft.delimiterChoice == choice && !draft.usesCustomDelimiter)
        return Button {
            draft.setDelimiterChoice(choice)
        } label: {
            Text(choice.shortLabel)
                .font(choice == .tab ? DesignTokens.font(.caption) : DesignTokens.font(.mono))
                .foregroundColor(active ? palette.textPrimary : palette.textSecondary)
                .padding(.horizontal, 7)
                .frame(height: DesignTokens.Control.minHitTarget)
                .background(RoundedRectangle(cornerRadius: 3).fill(active ? palette.surface : palette.surfaceMuted))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(active ? palette.accent : palette.border))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel("Delimiter \(choice.rawValue)")
    }

    private var numbersSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            DividerLine()
            SectionHeading("Numbers & dates")
            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                FormRow(label: "Decimal", error: draft.fieldError(.decimal)) {
                    FieldSurface {
                        TextField(".", text: Binding(
                            get: { String(draft.config.decimalSeparator) },
                            set: { newValue in
                                guard let character = newValue.first,
                                      !character.isNewline,
                                      character != draft.config.decimalSeparator else { return }
                                draft.config.decimalSeparator = character
                                draft.configChanged()
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(DesignTokens.font(.mono))
                    }
                    .frame(width: 50)
                }
                .accessibilityIdentifier(EX.importDecimal)

                FormRow(label: "Thousands", error: draft.fieldError(.thousands)) {
                    FieldSurface {
                        TextField("—", text: Binding(
                            get: { draft.config.thousandsSeparator.map(String.init) ?? "" },
                            set: { newValue in
                                let character = newValue.first.flatMap { $0.isNewline ? nil : $0 }
                                guard character != draft.config.thousandsSeparator else { return }
                                draft.config.thousandsSeparator = character
                                draft.configChanged()
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(DesignTokens.font(.mono))
                    }
                    .frame(width: 50)
                }
                .accessibilityIdentifier(EX.importThousands)
            }
            FormRow(
                label: "Date format",
                hint: "Dates are only inferred when a format is declared; ambiguous formats are never guessed.",
                error: draft.fieldError(.dates)
            ) {
                datePickerPicker
            }
            .accessibilityIdentifier(EX.importDate)
            FormRow(label: "Locale") {
                localeField
            }
            .accessibilityIdentifier(EX.importLocale)
        }
    }

    // MARK: Shared field controls (CSV Parsing / Numbers & dates and the JSON
    // Decoding group render the same FROZEN fields)

    private var encodingPicker: some View {
        Picker("", selection: Binding(
            get: { EncodingChoice.matching(draft.config.encoding) },
            set: { choice in
                guard choice.encoding != draft.config.encoding else { return }
                draft.config.encoding = choice.encoding
                draft.configChanged()
            }
        )) {
            ForEach(EncodingChoice.allCases) { choice in
                Text(choice.rawValue).tag(choice)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func encodingPickerRow(hint: String?) -> some View {
        FormRow(label: "Encoding", hint: hint, error: draft.fieldError(.encoding)) {
            encodingPicker
        }
        .accessibilityIdentifier(EX.importEncoding)
    }

    private var datePickerPicker: some View {
        Picker("", selection: Binding(
            get: { draft.dateChoice },
            set: { draft.setDateChoice($0) }
        )) {
            ForEach(DateFormatChoice.allCases) { choice in
                Text(choice.rawValue).tag(choice)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var datePickerRow: some View {
        FormRow(label: "Date format", error: draft.fieldError(.dates)) {
            datePickerPicker
        }
        .accessibilityIdentifier(EX.importDate)
    }

    private var localeField: some View {
        FieldSurface {
            TextField("en_US_POSIX", text: Binding(
                get: { draft.config.localeIdentifier ?? "en_US_POSIX" },
                set: { newValue in
                    let identifier = newValue.isEmpty ? nil : newValue
                    guard identifier != draft.config.localeIdentifier else { return }
                    draft.config.localeIdentifier = identifier
                    draft.configChanged()
                }
            ))
            .textFieldStyle(.plain)
            .font(DesignTokens.font(.mono))
        }
        .accessibilityIdentifier(EX.importLocale)
    }

    private var localeRow: some View {
        FormRow(label: "Locale") {
            localeField
        }
    }

    private var missingSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            DividerLine()
            HStack(spacing: DesignTokens.Space.s1) {
                SectionHeading("Missing values")
                Text("affects null").font(DesignTokens.font(.caption)).foregroundColor(palette.textSecondary)
            }
            FormRow(
                label: "Null tokens",
                hint: "Only unquoted fields are affected. Quoted values are literal: \"NA\" is the text NA, \"\" is an empty string."
            ) {
                FieldSurface {
                    TextField("NA, N/A, null…", text: Binding(
                        get: { draft.nullTokensText },
                        set: { draft.setNullTokens($0) }
                    ))
                    .textFieldStyle(.plain)
                    .font(DesignTokens.font(.mono))
                }
                .accessibilityIdentifier(EX.importNullTokens)
            }
            RadioRow(
                title: "Empty unquoted field = null",
                detail: "Recommended when blanks mean “missing”.",
                selected: draft.config.emptyStringPolicy == .missing
            ) {
                draft.config.emptyStringPolicy = .missing
                draft.configChanged()
            }
            RadioRow(
                title: "Empty unquoted field is kept as an empty string",
                detail: "Only string columns can store it; numeric columns then fail conversion → null/invalid.",
                selected: draft.config.emptyStringPolicy == .emptyString
            ) {
                draft.config.emptyStringPolicy = .emptyString
                draft.configChanged()
            }
            .accessibilityIdentifier(EX.importEmptyPolicy)
        }
    }

    private var malformedSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            DividerLine()
            HStack(spacing: DesignTokens.Space.s1) {
                SectionHeading("Malformed rows")
                Text("never silent").font(DesignTokens.font(.caption)).foregroundColor(palette.textSecondary)
            }
            ForEach(MalformedRowPolicy.allCases, id: \.rawValue) { policy in
                RadioRow(
                    title: policyTitle(policy),
                    detail: policyDetail(policy),
                    selected: draft.config.malformedRowPolicy == policy
                ) {
                    draft.config.malformedRowPolicy = policy
                    draft.configChanged()
                }
            }
            .accessibilityIdentifier(EX.importMalformed)

            if draft.isJSONFormat {
                Text(JSONCopy.malformedJSONHint)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            FormRow(
                label: "Invalid values",
                hint: "Only used when an explicit type override cannot convert a value."
            ) {
                Picker("", selection: Binding(
                    get: { draft.config.invalidValuePolicy },
                    set: { policy in
                        guard policy != draft.config.invalidValuePolicy else { return }
                        draft.config.invalidValuePolicy = policy
                        draft.configChanged()
                    }
                )) {
                    ForEach(InvalidValuePolicy.allCases, id: \.self) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(EX.importInvalidPolicy)
            }
        }
    }

    private func policyTitle(_ policy: MalformedRowPolicy) -> String {
        switch policy {
        case .fail: return "Fail — stop at the first malformed row"
        case .skip: return "Skip — drop and count the row"
        case .quarantine: return "Quarantine — keep the raw text"
        }
    }

    private func policyDetail(_ policy: MalformedRowPolicy) -> String {
        switch policy {
        case .fail: return "No dataset is created (default)."
        case .skip: return "The row is listed in the import report."
        case .quarantine: return "The row is counted and its raw text is kept for inspection."
        }
    }

    @ViewBuilder
    private var typeSection: some View {
        DividerLine()
        HStack(spacing: DesignTokens.Space.s1) {
            SectionHeading("Column types")
            if draft.previewResult == nil {
                Text("appears after preview").font(DesignTokens.font(.caption)).foregroundColor(palette.textSecondary)
            }
        }
        .accessibilityIdentifier(EX.importTypes)

        if let result = draft.previewResult {
            Text("Inferred types can be overridden per column. An override never destroys the original source values; it re-runs on Update preview.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(result.schema, id: \.name) { spec in
                let jsonNote = draft.isJSONFormat
                    ? draft.jsonColumnNote(column: spec.name, type: spec.type)
                    : nil
                HStack(spacing: DesignTokens.Space.s2) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(spec.name)
                            .font(DesignTokens.font(.body))
                            .foregroundColor(palette.textPrimary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let jsonNote {
                            Text(jsonNote.text)
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(jsonNote.isWarning ? palette.warningText : palette.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    if draft.conversionWarnings.contains(where: { $0.column == spec.name && $0.failed > 0 })
                        || (jsonNote?.isWarning ?? false) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 10))
                            .foregroundColor(palette.warningText)
                            .accessibilityLabel(jsonNote?.isWarning == true ? "column warning" : "conversion failures")
                    }
                    Picker("", selection: Binding(
                        get: { draft.config.columnTypeOverrides[spec.name] ?? spec.type },
                        set: { newType in
                            let current = draft.config.columnTypeOverrides[spec.name] ?? spec.type
                            guard newType != current else { return }
                            draft.setTypeOverride(column: spec.name, type: newType == spec.type ? nil : newType)
                        }
                    )) {
                        ForEach(ColumnType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 108)
                    .accessibilityIdentifier(EX.importType(spec.name))
                    .accessibilityLabel("Type for \(spec.name), inferred \(spec.type.displayName)")
                }
                .frame(height: 24)
            }
            if !draft.conversionWarnings.isEmpty {
                conversionSection
            }
        } else {
            Text("Waiting for preview…")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
    }

    private var conversionSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            ForEach(draft.conversionWarnings, id: \.column) { conversion in
                InlineBanner(
                    kind: .warning,
                    title: "\(conversion.column) — \(Formatters.count(conversion.failed)) values could not convert to \(conversion.appliedType.displayName)",
                    detail: "Examples: \(conversion.failedExamples.joined(separator: ", ")). Policy: \(conversion.policy.displayName). Change the type or the invalid-value policy."
                )
            }
        }
        .padding(.top, DesignTokens.Space.s1)
    }

    // MARK: - Sample (right)

    private var sample: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
                sampleHeader
                if draft.isPreviewRunning {
                    readingCard
                } else if let result = draft.previewResult {
                    reportCard(result.report)
                    if let page = draft.previewRows, !page.columns.isEmpty {
                        let types = Dictionary(
                            draft.previewResult?.schema.map { ($0.name, $0.type) } ?? [],
                            uniquingKeysWith: { first, _ in first }
                        )
                        sampleTable(page, types: types)
                    }
                    if draft.previewIsStale {
                        InlineBanner(
                            kind: .info,
                            title: "Settings changed — the sample above is stale",
                            detail: "Run Update preview to see the effect of these settings. Load full file uses the new settings."
                        )
                    }
                } else {
                    emptySample
                }
            }
            .padding(DesignTokens.Space.s3)
        }
        .background(palette.surfaceMuted)
        .accessibilityIdentifier(EX.importSample)
    }

    private var sampleHeader: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            SectionHeading("Sample")
            if let result = draft.previewResult {
                Text("\(Formatters.count(result.report.rowsImported)) loaded · generation \(result.generation)")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
            }
            Spacer(minLength: 0)
            if draft.isPreflighting {
                ProgressView().controlSize(.mini)
            }
        }
    }

    private var readingCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                ProgressView().controlSize(.small)
                Text("Reading file…")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                Spacer()
                Button("Stop waiting") { draft.cancelPreviewRun() }
                    .buttonStyle(DSButtonStyle(kind: .quiet))
            }
            Text("Import has no progress API; the operation is indeterminate. The form stays readable and cancel discards the draft.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DesignTokens.Space.s3)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reading file, indeterminate")
    }

    private var emptySample: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            ZStack {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card)
                    .fill(palette.surface)
                    .frame(height: 120)
                VStack(spacing: DesignTokens.Space.s1) {
                    Image(systemName: "tablecells")
                        .font(.system(size: 18))
                        .foregroundColor(palette.textSecondary)
                    Text("No sample parsed yet")
                        .font(DesignTokens.font(.section))
                        .foregroundColor(palette.textSecondary)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))

            Text(draft.isJSONFormat
                ? JSONCopy.emptySampleGuidance
                : "Set parsing and missing-value policy, then preview. A preview builds a temporary dataset; nothing is added to the project until you load one.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            DividerLine()
            Text("⚠ No preview has been run. Counts and types below are unknown, not zero.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.warningText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func reportCard(_ report: ImportReport) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Import report")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                StatusChip(
                    report.isPartial ? "partial" : "complete",
                    kind: report.isPartial ? .warning : .success,
                    icon: report.isPartial ? "exclamationmark.triangle" : "checkmark"
                )
                if draft.isJSONFormat, let warnings = draft.jsonReportWarnings, !warnings.isEmpty {
                    if !warnings.nestedColumns.isEmpty {
                        StatusChip(JSONCopy.nestedChip(columns: warnings.nestedColumns.count), kind: .warning, icon: "exclamationmark.triangle")
                    }
                    if !warnings.outOfRangeColumns.isEmpty {
                        StatusChip(draft.jsonOutOfRangeChip ?? JSONCopy.outOfRangeChipFallback, kind: .warning, icon: "exclamationmark.triangle")
                    }
                    if !warnings.mixedColumns.isEmpty {
                        StatusChip(JSONCopy.mixedChip(columns: warnings.mixedColumns.count), kind: .warning, icon: "exclamationmark.triangle")
                    }
                }
                Spacer()
                if report.issuesTruncated {
                    StatusChip("issues truncated", kind: .warning, icon: "exclamationmark.triangle")
                }
            }
            .accessibilityIdentifier(EX.importReport)

            VStack(spacing: 2) {
                KeyValueRow("Rows read", Formatters.count(report.rowsRead), mono: true)
                KeyValueRow("Rows loaded", Formatters.count(report.rowsImported), mono: true)
                KeyValueRow("Skipped", Formatters.count(report.rowsSkipped), mono: true)
                KeyValueRow("Quarantined", Formatters.count(report.rowsQuarantined), mono: true)
                KeyValueRow("Not loaded (preview limit)", Formatters.count(report.rowsOmitted), mono: true)
            }

            Text("\(Formatters.count(report.rowsImported)) + \(Formatters.count(report.rowsSkipped)) + \(Formatters.count(report.rowsQuarantined)) + \(Formatters.count(report.rowsOmitted)) = \(Formatters.count(report.rowsRead)) rows read.")
                .font(DesignTokens.font(.mono))
                .monospacedDigit()
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if report.rowsSkipped > 0 || report.rowsQuarantined > 0 {
                InlineBanner(
                    kind: .warning,
                    title: "\(Formatters.count(report.rowsSkipped)) rows skipped · \(Formatters.count(report.rowsQuarantined)) quarantined",
                    detail: "Import never discards rows silently: they are counted here and listed in the report."
                )
            }
            if !report.conversions.isEmpty {
                ForEach(report.conversions, id: \.column) { conversion in
                    if conversion.failed > 0 {
                        InlineBanner(
                            kind: .warning,
                            title: "\(conversion.column) — \(Formatters.count(conversion.failed)) failed conversions",
                            detail: "Examples: \(conversion.failedExamples.joined(separator: ", ")). Policy: \(conversion.policy.displayName)."
                        )
                    }
                }
            }
        }
        .padding(DesignTokens.Space.s3)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))
    }

    private func sampleTable(_ page: PreviewPage, types: [String: ColumnType]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header and body share one horizontal scroll so the fixed column
            // widths never impose a minimum width on the sheet (otherwise the
            // two-pane layout is pushed off-screen).
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("#")
                            .frame(width: 34, alignment: .leading)
                        ForEach(page.columns, id: \.self) { column in
                            Text(column)
                                .lineLimit(1)
                                .frame(width: 88, alignment: .leading)
                        }
                    }
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .padding(.horizontal, DesignTokens.Space.s1)
                    .frame(height: 24)
                    .background(palette.surfaceMuted)

                    ForEach(Array(page.rowIDs.prefix(5).enumerated()), id: \.element) { index, rowID in
                        HStack(spacing: 0) {
                            Text("\(rowID + 1)")
                                .font(DesignTokens.font(.mono))
                                .monospacedDigit()
                                .foregroundColor(palette.textSecondary)
                                .frame(width: 34, alignment: .leading)
                            ForEach(Array(page.columns.enumerated()), id: \.element) { columnIndex, column in
                                let cell = page.cells[safe: index]?[safe: columnIndex] ?? .null
                                CellStatusView(cell: cell, type: types[column] ?? .string)
                                    .frame(width: 88, alignment: .leading)
                            }
                        }
                        .frame(height: DesignTokens.Control.tableRowHeight)
                        Rectangle().fill(palette.border).frame(height: 1)
                    }
                }
            }
            Text("First 5 of \(Formatters.count(page.cells.count)) preview rows · preview is not a representative sample")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface)
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Text("Nothing is written to the project until you load a dataset.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Spacer(minLength: DesignTokens.Space.s2)
            Button("Cancel") {
                requestClose()
            }
            .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
            .keyboardShortcut(.cancelAction)
            .disabled(draft.isFullRunning)
            .focused($focus, equals: .cancel)
            .accessibilityIdentifier(EX.importSheet + "-CANCEL")

            Button(draft.previewResult == nil ? draft.scopeTitle : "Update preview") {
                draft.runPreview(update: draft.previewResult != nil)
            }
            .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
            .disabled(!draft.canPreview)
            .focused($focus, equals: .preview)
            .accessibilityIdentifier(EX.importPreview)

            Button {
                loadFull()
            } label: {
                HStack(spacing: DesignTokens.Space.s1) {
                    if draft.isFullRunning { ProgressView().controlSize(.mini) }
                    Text(draft.isFullRunning ? "Reading file…" : "Load full file")
                }
            }
            .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
            .disabled(draft.previewResult == nil || !draft.canLoadFull)
            .focused($focus, equals: .loadFull)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier(EX.importLoadFull)
            .help(draft.previewResult == nil ? "Run a preview first, then load the full file" : "Import every row and replace the preview dataset")
        }
        .padding(.horizontal, DesignTokens.Space.s4)
        .frame(height: 54)
        .background(palette.surfaceMuted)
    }

    // MARK: - Actions

    private func requestClose() {
        // Full import has no cancellation contract; do not promise a discard
        // while the engine is already writing/adopting the dataset (M-04).
        guard !draft.isFullRunning else { return }
        if draft.previewResult != nil || draft.isPreviewRunning {
            showDiscardConfirm = true
        } else {
            draft.cancelAndCleanup()
            onClose()
            dismiss()
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.commaSeparatedText, .tabSeparatedText, .plainText, .json]
        panel.allowsOtherFileTypes = true
        panel.message = "Choose a CSV, TSV, or JSON file. The source file is never modified."
        if panel.runModal() == .OK, let url = panel.url {
            draft.chooseFile(url)
            if url.pathExtension.lowercased() == "tsv" {
                draft.config.delimiter = "\t"
                draft.configChanged()
            }
            focus = .preview
        }
    }

    private func loadFull() {
        Task {
            do {
                let outcome = try await draft.loadFull()
                try await onFinished(outcome.handle, outcome.result, outcome.url)
                dismiss()
            } catch {
                draft.present(error: error)
            }
        }
    }
}
