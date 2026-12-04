// DataPrep Studio — Workspace (P5): TASK-P5-006 Guided Challenges panel.
//
// Bottom in-flow tray (never an overlay/modal). Collapsed = one 32 pt header;
// expanded = Objective / Expected outcome & check / Hints, capped at 40% of the
// minimum window. Start/Reset are the only flow-replacing actions and both ask
// for confirmation (native alerts).

import SwiftUI
import Domain
import Challenges
import ExploreUI

// MARK: - Tray

public struct ChallengeTrayView: View {
    @ObservedObject var model: WorkspaceModel
    @Environment(\.palette) private var palette

    @State private var pendingStart: GuidedChallenge?
    @State private var confirmReset = false
    @FocusState private var focusedAction: String?

    public init(model: WorkspaceModel) {
        self.model = model
    }

    private var session: ChallengeSession { model.challenge }

    private var statusText: String {
        if case .failed = session.loadState { return "Could not load" }
        if session.loadState == .loading { return "Loading" }
        if session.checkState == .checking { return "Checking" }
        if session.checkState == .resultChanged || model.challengeNeedsRecheck {
            return "Check again"
        }
        switch session.checkState {
        case .notChecked: return "Not checked"
        case .passed: return "Passed"
        case .notYet: return "Not yet"
        case .cancelled: return "Cancelled"
        case .checking: return "Checking"
        case .resultChanged: return "Check again"
        }
    }

    private var statusKind: StatusKind {
        if case .failed = session.loadState { return .error }
        if session.loadState == .loading { return .neutral }
        if session.checkState == .checking { return .accent }
        if session.checkState == .resultChanged || model.challengeNeedsRecheck { return .warning }
        switch session.checkState {
        case .passed: return .success
        case .notYet, .cancelled: return .warning
        case .notChecked: return .neutral
        default: return .neutral
        }
    }

    private enum StatusKind { case neutral, accent, success, warning, error }

    public var body: some View {
        VStack(spacing: 0) {
            DividerLine()
            header
            if !session.isCollapsed {
                if session.loadState == .loading {
                    loadingBody
                } else if case .failed(let reason) = session.loadState {
                    loadErrorBody(reason)
                } else if session.activeChallenge != nil {
                    activeBody
                } else {
                    emptyBody
                }
            }
        }
        .background(palette.surface)
        .overlay(alignment: .top) { Rectangle().fill(palette.border).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.challengePanel)
        .accessibilityLabel("Guided challenges")
        .alert("Replace the current flow?", isPresented: Binding(
            get: { pendingStart != nil },
            set: { if !$0 { pendingStart = nil } }
        ), presenting: pendingStart) { challenge in
            Button("Cancel", role: .cancel) { pendingStart = nil }
            Button("Start challenge") {
                pendingStart = nil
                Task { await model.startChallenge(challenge.id) }
            }
        } message: { challenge in
            Text("Starting “\(challenge.title)” loads its starting dataset and replaces the current flow. The previous flow stays in undo history.")
        }
        .alert("Reset this challenge?", isPresented: $confirmReset) {
            Button("Reset challenge", role: .destructive) {
                confirmReset = false
                Task { await model.resetActiveChallenge() }
            }
            Button("Cancel", role: .cancel) { confirmReset = false }
        } message: {
            Text("This restores the starting dataset and clears your hints and check result. Your current flow can be undone with ⌘Z.")
        }
        .onExitCommand {
            // The modifier is on the tray subtree, so Esc only reaches it when
            // focus is inside the panel (a11y plan §3).
            model.closeChallengePanel()
        }
        .onAppear {
            focusedAction = session.activeChallenge == nil ? WX.challengeClose : "hints"
        }
        .onChange(of: model.challengeOpenFocusRequest) { _ in
            focusedAction = session.activeChallenge == nil ? WX.challengeClose : "hints"
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Image(systemName: "flag.checkered")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(palette.textSecondary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text("Guided challenges")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textPrimary)
                .lineLimit(1)
                .accessibilityIdentifier(WX.challengeTitle)
            if let active = session.activeChallenge, session.isCollapsed {
                Text("· \(active.title)")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
            }
            if let active = session.activeChallenge {
                if !session.isCollapsed {
                    Text("Challenge \(active.number) of 3")
                        .font(DesignTokens.font(.mono))
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                }
            } else {
                Text("3 curated challenges")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
            }
            if session.activeChallenge != nil || session.loadState != .idle {
                statusChip
            }
            Spacer(minLength: DesignTokens.Space.s2)
            if session.activeChallenge != nil {
                hintsHeaderButton
                headerButton("Change", id: WX.challengeChange, help: "Choose another challenge") {
                    model.showChallengePicker()
                }
                .disabled(session.isChecking || session.loadState == .loading)
                if !session.isCollapsed {
                    headerButton("Reset", id: WX.challengeReset, help: "Reset this challenge") {
                        confirmReset = true
                    }
                    .disabled(session.isChecking || session.loadState == .loading)
                }
                headerButton(session.isCollapsed ? "Expand" : "Collapse",
                             id: WX.challengeCollapse,
                             help: session.isCollapsed ? "Expand the panel" : "Collapse the panel") {
                    model.toggleChallengeCollapsed()
                }
            }
            headerButton("Close", id: WX.challengeClose, help: "Close the panel") {
                model.closeChallengePanel()
            }
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .frame(height: 32)
        .background(palette.surfaceElevated)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(headerAccessibilityLabel)
    }

    private var headerAccessibilityLabel: String {
        if let active = session.activeChallenge {
            return "Guided challenges. Challenge \(active.number) of 3. \(active.title). \(statusText)."
        }
        return "Guided challenges. 3 curated challenges."
    }

    private var statusChip: some View {
        HStack(spacing: 4) {
            Circle().fill(statusColor).frame(width: 6, height: 6)
            Text(statusText)
                .font(DesignTokens.font(.caption))
                .foregroundColor(statusTextColor)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
            .fill(statusColor.opacity(0.12)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status \(statusText)")
        .accessibilityIdentifier(WX.challengeStatus)
    }

    private var statusColor: Color {
        switch statusKind {
        case .neutral: return palette.textSecondary
        case .accent: return palette.accent
        case .success: return palette.success
        case .warning: return palette.warning
        case .error: return palette.error
        }
    }

    private var statusTextColor: Color {
        switch statusKind {
        case .success: return palette.successText
        case .warning: return palette.warningText
        case .error: return palette.errorText
        default: return palette.textSecondary
        }
    }

    private var hintsHeaderButton: some View {
        Button {
            model.showNextChallengeHint()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "lightbulb").font(.system(size: 10))
                Text("Hints (\(session.hintsShown) of \(session.activeChallenge?.hintCount ?? 0))")
                    .font(DesignTokens.font(.caption))
            }
            .foregroundColor(palette.textSecondary)
            .frame(height: DesignTokens.Control.minHitTarget)
            .padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
        .disabled(session.activeChallenge == nil
                  || session.hintsShown >= (session.activeChallenge?.hintCount ?? 0))
        .accessibilityIdentifier(WX.challengeHints)
        .accessibilityLabel("Hints, \(session.hintsShown) of \(session.activeChallenge?.hintCount ?? 0) shown")
        .focused($focusedAction, equals: "hints")
    }

    private func headerButton(_ title: String, id: String, help: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .frame(minWidth: 24, minHeight: DesignTokens.Control.minHitTarget)
                .padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityIdentifier(id)
        .accessibilityLabel(title)
        .focused($focusedAction, equals: id)
    }

    // MARK: - Empty

    private var emptyBody: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Text("Practise on a curated dataset")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textPrimary)
            Text("Challenges are optional. Starting one replaces the current flow after confirmation; the previous flow stays in undo history.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(ChallengeCatalog.all) { challenge in
                    HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Space.s2) {
                        Text("\(challenge.number).")
                            .font(DesignTokens.font(.mono))
                            .foregroundColor(palette.textSecondary)
                            .frame(width: 18, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(challenge.title)
                                .font(DesignTokens.font(.body))
                                .foregroundColor(palette.textPrimary)
                            Text(challenge.datasetSummary)
                                .font(DesignTokens.font(.mono))
                                .foregroundColor(palette.textSecondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(oneLineObjective(challenge))
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Start") { requestStart(challenge) }
                            .buttonStyle(DSButtonStyle(kind: .secondary, height: 24))
                            .accessibilityIdentifier(WX.challengeStart(challenge.id))
                            .accessibilityLabel("Start \(challenge.title)")
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.challengePanelBody)
    }

    private func oneLineObjective(_ challenge: GuidedChallenge) -> String {
        switch challenge.id {
        case "retail-clean": return "Trim, dedupe, convert, keep NULLs"
        case "orders-customers": return "Left join, keep unmatched orders"
        default: return "Unpivot months, aggregate totals"
        }
    }

    // MARK: - Loading / load error

    private var loadingBody: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                ProgressView().controlSize(.small)
                Text("Loading \(session.activeChallenge?.datasets.first?.fileName ?? "the dataset")…")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
            }
            Text("The current flow is not changed until the dataset has loaded.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Button("Cancel") { model.cancelChallengeLoad() }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: 24))
                .accessibilityIdentifier(WX.challengeCancelLoad)
                .accessibilityLabel("Cancel loading")
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.challengePanelBody)
    }

    private func loadErrorBody(_ reason: String) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            InlineBanner(kind: .error,
                         title: "Couldn't load the starting dataset.",
                         detail: reason)
            HStack(spacing: DesignTokens.Space.s2) {
                if let active = session.activeChallenge {
                    Button("Retry") { Task { await model.startChallenge(active.id) } }
                        .buttonStyle(DSButtonStyle(kind: .primary, height: 24))
                        .accessibilityIdentifier(WX.challengeRetry)
                }
                Button("Choose another challenge") { model.showChallengePicker() }
                    .buttonStyle(DSButtonStyle(kind: .secondary, height: 24))
                    .accessibilityIdentifier(WX.challengeChooseAnother)
            }
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.challengePanelBody)
    }

    // MARK: - Active

    private var activeBody: some View {
        GeometryReader { proxy in
            Group {
                if proxy.size.width < 1180 {
                    // 1100×700 layout (a11y plan §2.4): two columns, hints
                    // full-width below.
                    VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                        HStack(alignment: .top, spacing: DesignTokens.Space.s3) {
                            objectiveColumn.frame(maxWidth: .infinity, alignment: .leading)
                            expectedColumn.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: activeBodyHeight * 0.60)
                        hintsColumn.frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    HStack(alignment: .top, spacing: DesignTokens.Space.s3) {
                        objectiveColumn
                            .frame(maxWidth: .infinity, alignment: .leading)
                        expectedColumn
                            .frame(maxWidth: .infinity, alignment: .leading)
                        hintsColumn
                            .frame(width: 260, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.vertical, DesignTokens.Space.s2)
            .frame(width: proxy.size.width, height: activeBodyHeight, alignment: .top)
        }
        .frame(height: activeBodyHeight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.challengePanelBody)
    }

    /// Expanded panel ≤ 40% of the minimum window height (P5-A1); the body
    /// scrolls inside each column when the content is taller.
    private var activeBodyHeight: CGFloat {
        // FROZEN P5-A1 caps the whole expanded panel (header + divider + body)
        // at 40 % of the minimum window: 280 - 32 header - 1 divider = 247.
        (DesignTokens.Control.minWindow.height * 0.4 - 33).rounded(.down)
    }

    private var objectiveColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
                Text("Objective")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                if let challenge = session.activeChallenge {
                    Text(challenge.objective)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    FieldLabel("Starting dataset")
                    ForEach(challenge.datasets, id: \.fileName) { dataset in
                        Text(dataset.displayName)
                            .font(DesignTokens.font(.mono))
                            .foregroundColor(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var expectedColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
                Text("Expected outcome")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                if let challenge = session.activeChallenge {
                    Text(challenge.expectedSummary)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let target = session.targetDescription ?? model.challengeTarget?.title,
                   !target.isEmpty {
                    Text(session.checkState == .checking
                         ? (session.targetDescription ?? "Checking: \(target)")
                         : targetLine)
                        .font(DesignTokens.font(.mono))
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                } else {
                    Text("No step selected. The check uses the last terminal step.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
                checkActionRow
                resultBody
                if let report = session.report, !report.checks.isEmpty,
                   !model.challengeNeedsRecheck,
                   session.checkState == .passed || session.checkState == .notYet {
                    checkList(report)
                } else if let previous = session.previousReport,
                          session.checkState == .cancelled {
                    Text("Previous result")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    checkList(previous)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var targetLine: String {
        guard let target = model.challengeTarget else {
            return "No step selected. The check uses the last terminal step."
        }
        if target.canCheck {
            return "Checking: \(target.title) · \(target.rowCount.formatted()) × \(target.columnCount)"
        }
        return target.reason ?? "Run the step first, then check its result."
    }

    private var checkActionRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            if session.checkState == .checking {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Button("Cancel check") { model.cancelChallengeCheck() }
                        .buttonStyle(DSButtonStyle(kind: .secondary, height: 24))
                        .accessibilityIdentifier(WX.challengeCancelCheck)
                }
            } else {
                HStack(spacing: DesignTokens.Space.s2) {
                    if session.checkState == .passed && !model.challengeNeedsRecheck {
                        if let active = session.activeChallenge, active.number < 3 {
                            Button("Next challenge") {
                                if let next = ChallengeCatalog.all.first(where: {
                                    $0.number == active.number + 1
                                }) {
                                    requestStart(next)
                                }
                            }
                            .buttonStyle(DSButtonStyle(kind: .primary, height: 24))
                            .accessibilityIdentifier(WX.challengeNext)
                        } else {
                            Button("Finish") { model.finishActiveChallenge() }
                                .buttonStyle(DSButtonStyle(kind: .primary, height: 24))
                                .accessibilityIdentifier(WX.challengeFinish)
                        }
                        Button("Check again") { model.checkChallengeResult() }
                            .buttonStyle(.plain)
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.accentText)
                            .accessibilityIdentifier(WX.challengeCheckAgain)
                    } else {
                        Button("Check result") { model.checkChallengeResult() }
                            .buttonStyle(DSButtonStyle(kind: .primary, height: 24))
                            .disabled(!(model.challengeTarget?.canCheck ?? false))
                            .help("Check the selected result against this challenge. Nothing is applied or run.")
                            .accessibilityIdentifier(WX.challengeCheck)
                            .accessibilityHint("Check the selected result against this challenge. Nothing is applied or run.")
                    }
                }
            }
            if let target = model.challengeTarget, !target.canCheck,
               session.checkState != .checking {
                Text(target.reason ?? "Run the step first, then check its result.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var resultBody: some View {
        if let error = session.lastError, session.checkState != .checking {
            InlineBanner(kind: .error, title: "Could not check this result.", detail: error)
        }
        if model.challengeNeedsRecheck, session.checkState != .checking {
            Text("Result changed during the check. Check again.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.warningText)
        } else {
            switch session.checkState {
            case .notChecked:
                Text("Check result when your flow is ready.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            case .checking:
                Text("Checking \(model.challengeTarget?.rowCount.formatted() ?? "the result") rows…")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            case .passed:
                Text("All \(session.report?.totalCount ?? 0) checks passed.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.successText)
            case .notYet:
                Text("\(session.report.map { $0.totalCount - $0.passedCount } ?? 0) of \(session.report?.totalCount ?? 0) checks not met. Your flow is unchanged.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.warningText)
            case .cancelled:
                Text("Check cancelled. Your flow was unchanged.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            case .resultChanged:
                Text("Result changed during the check. Check again.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.warningText)
            }
        }
    }

    private func checkList(_ report: ChallengeValidationReport) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(report.checks) { check in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: check.passed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(check.passed ? palette.success : palette.warning)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text("\(check.title) · expected \(check.expected)")
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(palette.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(check.passed ? "Passed" : "Not met")
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(check.passed ? palette.successText : palette.warningText)
                        }
                        Text("actual \(check.actual)")
                            .font(DesignTokens.font(.mono))
                            .foregroundColor(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(check.title), expected \(check.expected), actual \(check.actual), \(check.passed ? "passed" : "not met")")
                .accessibilityIdentifier(WX.challengeCheckRow(check.id))
            }
        }
    }

    private var hintsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
                Text("Hints")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                if let challenge = session.activeChallenge {
                    ForEach(0..<session.hintsShown, id: \.self) { index in
                        Text(challenge.hints[index])
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if session.hintsShown < challenge.hints.count {
                        Button("Show hint \(session.hintsShown + 1) of \(challenge.hints.count)") {
                            model.showNextChallengeHint()
                        }
                        .buttonStyle(DSButtonStyle(kind: .secondary, height: 24))
                        .accessibilityIdentifier(WX.challengeHintNext)
                    } else {
                        Text("All hints shown.")
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textSecondary)
                    }
                    Text("Hints are progressive and stay available after a failed check.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Confirmation

    private func requestStart(_ challenge: GuidedChallenge) {
        if model.hasNodes {
            pendingStart = challenge
        } else {
            Task { await model.startChallenge(challenge.id) }
        }
    }
}
