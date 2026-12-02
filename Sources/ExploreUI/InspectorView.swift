// DataPrep Studio — Explore (P2): inspector with Profile and Diagnostics.
//
// Basis is part of the value, never a tooltip: every sampled statistic carries
// `~` and a text label, and `exact` is only shown when the engine says so
// (gate B-02). Diagnostics show only engine fields (severity/code/message/
// column) — no invented evidence or suggested actions.

import SwiftUI
import Domain
import DataEngine

public enum InspectorTab {
    case profile
    case diagnostics
}

public struct InspectorView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel
    @Binding var tab: InspectorTab

    public init(model: ExploreModel, tab: Binding<InspectorTab>) {
        self.model = model
        self._tab = tab
    }

    public var body: some View {
        VStack(spacing: 0) {
            tabs
            DividerLine()
            switch tab {
            case .profile:
                ProfilePanelView(model: model)
            case .diagnostics:
                DiagnosticsPanelView(model: model)
            }
        }
        .frame(width: DesignTokens.Control.inspectorWidth)
        .background(palette.surface)
        .accessibilityIdentifier(EX.inspector)
        .accessibilityLabel("Inspector, \(tab == .profile ? "Profile" : "Diagnostics")")
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            tabButton("Profile", isActive: tab == .profile, badge: nil) {
                tab = .profile
            }
            .accessibilityIdentifier(EX.profileTab)
            tabButton(
                "Diagnostics",
                isActive: tab == .diagnostics,
                badge: model.diagnosticsSummary.codeCount > 0 ? model.diagnosticsSummary.badgeText : nil
            ) {
                tab = .diagnostics
            }
            .accessibilityIdentifier(EX.diagnosticsTab)
            Spacer(minLength: 0)
        }
        .frame(height: 34)
        .background(palette.surface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .bottom)
    }

    private func tabButton(_ title: String, isActive: Bool, badge: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.Space.s1) {
                Text(title)
                    .font(DesignTokens.font(.section))
                    .foregroundColor(isActive ? palette.accentText : palette.textSecondary)
                if let badge {
                    StatusChip(badge, kind: .warning)
                }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .frame(maxHeight: .infinity)
            .background(isActive ? palette.accentMuted : Color.clear)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isActive ? palette.accent : Color.clear)
                    .frame(height: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityLabel(title + (badge.map { ", \($0)" } ?? ""))
    }
}

// MARK: - Profile panel

public struct ProfilePanelView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel

    public init(model: ExploreModel) {
        self.model = model
    }

    private var presentation: ProfilePresentation? {
        model.profileResult.map(ProfilePresentation.init)
    }

    public var body: some View {
        VStack(spacing: 0) {
            top
            DividerLine()
            if model.isProfileRunning { running }
            if let notice = model.profileNotice { noticeView(notice) }
            if model.profileResult == nil {
                unavailable
            } else {
                columnList
                DividerLine()
                detail
            }
        }
    }

    // MARK: Top

    private var top: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                modePicker
                Spacer(minLength: DesignTokens.Space.s1)
                if model.profileMode == .quick {
                    Button("Run full profile…") { model.runFullProfile() }
                        .buttonStyle(DSButtonStyle(kind: .secondary))
                        .disabled(model.isProfileRunning || model.phase != .resident)
                        .accessibilityIdentifier(EX.profileRunFull)
                        .accessibilityLabel("Run full profile")
                } else {
                    Button("Refresh") { model.refreshProfile() }
                        .buttonStyle(DSButtonStyle(kind: .secondary))
                        .accessibilityIdentifier(EX.profileRefresh)
                }
            }

            if let presentation {
                HStack(spacing: DesignTokens.Space.s2) {
                    if presentation.isSampled {
                        StatusChip("~ sampled \(presentation.basisCounts)", kind: .neutral, icon: nil, monospaced: false)
                            .accessibilityIdentifier(EX.profileBasis)
                            .accessibilityLabel(A11y.profileBasisLabel(basis: presentation.basis))
                    } else {
                        StatusChip("exact \(presentation.basisCounts)", kind: .success, icon: "checkmark")
                            .accessibilityIdentifier(EX.profileBasis)
                            .accessibilityLabel(A11y.profileBasisLabel(basis: presentation.basis))
                    }
                    if presentation.result.fromCache {
                        Text(presentation.cacheNote)
                            .font(DesignTokens.font(.caption))
                            .monospacedDigit()
                            .foregroundColor(palette.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                Text(presentation.isSampled ? presentation.quickHint : "Every stat below comes from a full scan; no statistic is labelled exact unless it is.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DesignTokens.Space.s3)
    }

    private var modePicker: some View {
        HStack(spacing: 0) {
            segment("Quick", active: model.profileMode == .quick) { model.showQuickProfile() }
                .accessibilityIdentifier("EX-PRF-MODE-QUICK")
            segment("Full", active: model.profileMode == .full) { model.runFullProfile() }
                .accessibilityIdentifier("EX-PRF-MODE-FULL")
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surfaceMuted))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
    }

    private func segment(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(DesignTokens.font(.caption))
                .foregroundColor(active ? palette.textPrimary : palette.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: DesignTokens.Control.minHitTarget)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(active ? palette.surface : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(active ? palette.border : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel("\(title) profile")
    }

    // MARK: Running / cancel

    private var running: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack {
                Text("Scanning \(model.profileProgress?.completedColumns ?? 0) of \(model.profileProgress?.totalColumns ?? model.schema.count) columns")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                Spacer()
                Text("\(Int(((model.profileProgress?.fraction ?? 0) * 100).rounded()))%")
                    .font(DesignTokens.font(.mono))
                    .monospacedDigit()
                    .foregroundColor(palette.textSecondary)
                Button("Cancel") { model.cancelFullProfile() }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .accessibilityIdentifier(EX.profileCancel)
                    .accessibilityLabel("Cancel full profile")
            }
            ProgressBar(fraction: model.profileProgress?.fraction ?? 0)
                .accessibilityIdentifier(EX.profileProgress)
                .accessibilityElement()
                .accessibilityLabel("Full profile progress")
                .accessibilityValue(model.profileProgress.map(A11y.progressLabel) ?? "starting")
            Text("Quick profile stays available. Cancel leaves the current quick profile unchanged.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DesignTokens.Space.s3)
        .background(palette.surfaceMuted)
        .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .bottom)
    }

    private func noticeView(_ notice: ProfileNotice) -> some View {
        Group {
            switch notice {
            case .cancelled:
                InlineBanner(
                    kind: .info,
                    title: "Full profile cancelled",
                    detail: "No partial result was saved; the previous profile is unchanged. Running again starts from row 0."
                ) {
                    Button("Run full profile again") { model.runFullProfile() }
                        .buttonStyle(DSButtonStyle(kind: .secondary))
                }
            case .failed(let message):
                InlineBanner(kind: .error, title: "Profile failed", detail: message)
            }
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s2)
    }

    private var unavailable: some View {
        VStack(spacing: DesignTokens.Space.s2) {
            Text("Profile unavailable")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textSecondary)
            if model.phase != .resident {
                Text("The dataset is not in memory. Reload it from its source to profile again.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(DesignTokens.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Column list

    private var columnList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.profileResult?.profiles ?? [], id: \.columnName) { profile in
                    columnRow(profile)
                    DividerLine()
                }
            }
        }
        .frame(maxHeight: 226)
    }

    private func columnRow(_ profile: ColumnProfile) -> some View {
        let isSelected = model.selectedProfileColumnName == profile.columnName
        return Button {
            model.selectProfileColumn(profile.columnName)
        } label: {
            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 10))
                    .foregroundColor(isSelected ? palette.accent : palette.textSecondary)
                    .frame(width: 12, height: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.columnName)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(1)
                    Text(metaLine(profile))
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: DesignTokens.Space.s1)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(rangeLine(profile))
                        .font(DesignTokens.font(.mono))
                        .monospacedDigit()
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                    StatusChip(
                        profile.statLabel.isSampled ? "~ sampled" : "✓ exact",
                        kind: profile.statLabel.isSampled ? .neutral : .success,
                        icon: nil
                    )
                }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.vertical, 5)
            .background(isSelected ? palette.accentMuted : Color.clear)
            .overlay(alignment: .leading) {
                if isSelected { Rectangle().fill(palette.accent).frame(width: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // R3-01: selection is exposed as `.isSelected`, never as a "current" item.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(EX.profileColumnRow(profile.columnName))
        .accessibilityLabel("\(profile.columnName), \(metaLine(profile)), \(rangeLine(profile))")
    }

    private func metaLine(_ profile: ColumnProfile) -> String {
        "\(profile.columnType.displayName) · missing \(Formatters.count(profile.missingCount))\(profile.statLabel.isSampled ? " (sample)" : "") · distinct \(Formatters.count(profile.distinctCount))"
    }

    private func rangeLine(_ profile: ColumnProfile) -> String {
        guard let presentation else { return "—" }
        let minText = presentation.statisticText(profile.min, type: profile.columnType)
        let maxText = presentation.statisticText(profile.max, type: profile.columnType)
        if minText == "—" && maxText == "—" { return "—" }
        return "\(minText) … \(maxText)"
    }

    // MARK: Detail

    private var detail: some View {
        ScrollView {
            if let profile = model.selectedProfile, let presentation = presentation {
                VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                    HStack(spacing: DesignTokens.Space.s1) {
                        Text("\(profile.columnName) — selected")
                            .font(DesignTokens.font(.section))
                            .foregroundColor(palette.textPrimary)
                        StatusChip(
                            profile.statLabel.isSampled ? "~ sampled" : "✓ exact",
                            kind: profile.statLabel.isSampled ? .neutral : .success
                        )
                        Spacer(minLength: 0)
                    }

                    VStack(spacing: 3) {
                        KeyValueRow("Missing", presentation.missingText(profile), mono: true)
                        KeyValueRow("Distinct", presentation.distinctText(profile), mono: true)
                        if profile.statLabel.isSampled {
                            KeyValueRow("Sample rows", Formatters.count(model.profileResult?.basis.rowsScanned ?? 0), mono: true)
                        } else {
                            KeyValueRow("Rows scanned", Formatters.count(model.profileResult?.basis.rowsScanned ?? 0), mono: true)
                        }
                        KeyValueRow("Min", presentation.statisticText(profile.min, type: profile.columnType), mono: true)
                        KeyValueRow("Max", presentation.statisticText(profile.max, type: profile.columnType), mono: true)
                    }

                    if let top = presentation.topValues(profile) {
                        DividerLine()
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Top values")
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.textSecondary)
                            ForEach(Array(top.enumerated()), id: \.offset) { _, item in
                                barRow(label: item.value, count: item.count, fraction: item.fraction)
                            }
                        }
                    } else {
                        Text(profile.columnType.isNumeric
                             ? "No top values for high-cardinality numeric columns."
                             : "No top values available for this column.")
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(profile.statLabel.isSampled
                         ? "Sample counts, not population totals. Row count is exact; per-column statistics are sampled until you run a full profile."
                         : "Counts are exact for this dataset. Grid filters do not change profile values.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(DesignTokens.Space.s3)
            } else {
                Text("Select a column to see its profile.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .padding(DesignTokens.Space.s3)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func barRow(label: String, count: Int, fraction: Double) -> some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Text(label)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textPrimary)
                .frame(width: 72, alignment: .leading)
                .lineLimit(1)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(palette.surfaceMuted)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(palette.chart1)
                        .frame(width: max(1, proxy.size.width * fraction))
                }
            }
            .frame(height: 6)
            Text(Formatters.count(count))
                .font(DesignTokens.font(.mono))
                .monospacedDigit()
                .foregroundColor(palette.textSecondary)
                .frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(Formatters.count(count))")
    }
}

// MARK: - Diagnostics panel

public struct DiagnosticsPanelView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel

    public init(model: ExploreModel) {
        self.model = model
    }

    private var summary: DiagnosticsSummary { model.diagnosticsSummary }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
                if summary.codeCount == 0 {
                    empty
                } else {
                    header
                    DividerLine()
                    ForEach(Array(summary.categories.enumerated()), id: \.element.id) { index, category in
                        categoryRow(category, index: index)
                    }
                    if let report = model.report {
                        DividerLine()
                        reportSection(report)
                    }
                }
            }
            .padding(DesignTokens.Space.s3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityIdentifier(EX.diagnosticsTab + "-PANEL")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Diagnostics")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                StatusChip(summary.badgeText, kind: .warning)
                Spacer(minLength: 0)
            }
            Text("From the import report. \(summary.summaryLine)")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Diagnostics")
                    .font(DesignTokens.font(.section))
                StatusChip("0", kind: .neutral)
            }
            Text("No issues found in this import.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textPrimary)
            Text("This import produced no malformed rows and no conversion failures.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier(EX.diagnosticsEmpty)
    }

    private func categoryRow(_ category: DiagnosticsSummary.Category, index: Int) -> some View {
        HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
            Image(systemName: category.severity == .error ? "xmark.octagon" : (category.severity == .warning ? "exclamationmark.triangle" : "info.circle"))
                .font(.system(size: 11))
                .foregroundColor(category.severity == .error ? palette.errorText : palette.warningText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: DesignTokens.Space.s1) {
                    Text(category.code)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                    Text("· \(Formatters.count(category.itemCount))")
                        .font(DesignTokens.font(.mono))
                        .monospacedDigit()
                        .foregroundColor(palette.textSecondary)
                }
                Text(category.message)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let column = category.column {
                    Text("column \(column)")
                        .font(DesignTokens.font(.caption))
                        .monospacedDigit()
                        .foregroundColor(palette.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(EX.diagnosticItem(index))
        .accessibilityLabel("\(category.severity == .error ? "Error" : "Warning"), \(category.code), \(Formatters.count(category.itemCount)), \(category.message)")
    }

    private func reportSection(_ report: ImportReport) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Text("Import report")
                .font(DesignTokens.font(.section))
            KeyValueRow("Rows read", Formatters.count(report.rowsRead), mono: true)
            KeyValueRow("Rows loaded", Formatters.count(report.rowsImported), mono: true)
            KeyValueRow("Skipped", Formatters.count(report.rowsSkipped), mono: true)
            KeyValueRow("Quarantined", Formatters.count(report.rowsQuarantined), mono: true)
            KeyValueRow("Not loaded", Formatters.count(report.rowsOmitted), mono: true)
            if report.issuesTruncated {
                Text("More issues were produced than retained; the report keeps up to 1,000.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !report.conversions.isEmpty {
                DividerLine()
                Text("Type conversion")
                    .font(DesignTokens.font(.section))
                ForEach(report.conversions, id: \.column) { conversion in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(conversion.column) → \(conversion.appliedType.displayName)\(conversion.keptOriginalValues ? " (kept original)" : "")")
                            .font(DesignTokens.font(.body))
                            .foregroundColor(palette.textPrimary)
                        Text("\(Formatters.count(conversion.failed)) of \(Formatters.count(conversion.attempted)) values failed\(conversion.failedExamples.isEmpty ? "" : ": \(conversion.failedExamples.joined(separator: ", "))") · policy \(conversion.policy.displayName)")
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(EX.diagnosticsReport)
    }
}

public extension InvalidValuePolicy {
    var displayName: String {
        switch self {
        case .keepOriginal: return "keep original"
        case .convertToNull: return "convert to null"
        case .rejectOperation: return "reject"
        }
    }
}
