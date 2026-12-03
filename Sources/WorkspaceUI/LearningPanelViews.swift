// DataPrep Studio — P5 learning layer views (TASK-P5-004).
//
// Concept card, quality hint and the Learn-more sheet. All three are inert
// presentations: they only call `WorkspaceModel` learning actions, never the
// execution engine. The card sits in the Config flow (never an overlay) and the
// hint sits in a header slot; both collapse to nothing when Learner Mode is off.
//
// Design: docs/design/p5/flow.md §4.1–§4.2, §5.4–§5.5 and
// docs/design/p5/a11y-keyboard.md §2.3 / §5. Tokens come from `DesignTokens`
// (FROZEN); no new colour or type size is introduced.

import SwiftUI
import Domain
import Learning
import ExploreUI

// MARK: - Concept card

struct LearningConceptCardView: View {
    @ObservedObject var model: WorkspaceModel
    let card: ConceptCard
    /// Called after Esc dismisses the card so focus can return to the header
    /// Learn action (design a11y-keyboard §2.3).
    let onExit: () -> Void
    @Environment(\.palette) private var palette
    @FocusState private var headerFocused: Bool
    @FocusState private var learnMoreFocused: Bool

    private var isExpanded: Bool { model.isLearningCardExpanded }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            collapsedRow
            if isExpanded {
                DividerLine()
                VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                    // Design flow §4.1 / risk table: the expanded card is capped
                    // at 40% of the minimum window height and scrolls inside, so
                    // the card actions (and the form below) stay reachable at
                    // 1100×700. No new size token: the cap is derived from the
                    // FROZEN minimum window.
                    ScrollView {
                        expandedBody
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("ws.learning.card.body")
                    cardActions
                }
                .padding(.horizontal, DesignTokens.Space.s3)
                .padding(.top, DesignTokens.Space.s2)
                .padding(.bottom, DesignTokens.Space.s2)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .fill(palette.surfaceMuted)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(palette.border)
        )
        // Fixed expanded height = 40% of the FROZEN minimum window (design flow
        // §4.1 risk table). The body scrolls internally and the actions stay
        // pinned, so Dismiss / Learn more are visible at 1100×700.
        .frame(height: isExpanded ? DesignTokens.Control.minWindow.height * 0.4 : nil,
               alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.learningCard)
        .accessibilityLabel("Concept card: \(card.title)")
        .onExitCommand {
            // A11y: Esc closes the card and returns focus to the Learn header
            // action; it never closes a hint (design a11y-keyboard §2.3).
            model.dismissLearningCard()
            headerFocused = false
            onExit()
        }
        .onChange(of: model.learnMoreCard) { newValue in
            // Focus returns to the button that opened the sheet (design
            // a11y-keyboard §2.3) once SwiftUI clears the item.
            if newValue == nil, isExpanded { learnMoreFocused = true }
        }
    }

    private var collapsedRow: some View {
        Button {
            model.toggleLearningCardExpansion()
        } label: {
            HStack(spacing: DesignTokens.Space.s2) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(palette.accentText)
                Text("What \(card.title) does")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                Text("· \(card.estimatedReadLabel)")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Spacer(minLength: 0)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(palette.textSecondary)
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .frame(minHeight: DesignTokens.Control.minHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($headerFocused)
        .accessibilityIdentifier(WX.learningCardToggle)
        .accessibilityLabel("Concept card: \(card.title). \(isExpanded ? "Expanded" : "Collapsed").")
        .accessibilityValue(model.learningCardAccessibilityValue)
        .help(isExpanded ? "Collapse the concept card" : "Expand the concept card")
    }

    private var expandedBody: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            section(title: "What", body: card.what)
            section(title: "Why", body: card.why)

            VStack(alignment: .leading, spacing: 2) {
                Text("Before → after")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Text(card.beforeAfter.before)
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textPrimary)
                Text(card.beforeAfter.after)
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textPrimary)
                Text(card.beforeAfter.caption)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(palette.warningText)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text(card.caution)
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

        }
    }

    /// Kept outside the internal scroll so Dismiss / Learn more never disappear
    /// below the fold at 1100×700.
    private var cardActions: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Button("Learn more") { model.openLearnMore() }
                .buttonStyle(DSButtonStyle(kind: .secondary))
                .focused($learnMoreFocused)
                .accessibilityIdentifier(WX.learningLearnMore)
                .help("Open the longer reference for this step")
            Spacer(minLength: 0)
            Button("Dismiss") { model.dismissLearningCard() }
                .buttonStyle(DSButtonStyle(kind: .quiet))
                .accessibilityIdentifier(WX.learningCardDismiss)
        }
    }

    private func section(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Text(body)
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Quality hint

struct LearningQualityHintView: View {
    @ObservedObject var model: WorkspaceModel
    let hint: QualityHint
    @Environment(\.palette) private var palette

    private var severityLabel: String {
        switch hint.severity {
        case .info: return "Info"
        case .warning: return "Warning"
        case .error: return "Error"
        }
    }

    private var severityColor: Color {
        switch hint.severity {
        case .info: return palette.accentText
        case .warning: return palette.warningText
        case .error: return palette.errorText
        }
    }

    private var severitySymbol: String {
        switch hint.severity {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
            Image(systemName: severitySymbol)
                .font(.system(size: 11))
                .foregroundColor(severityColor)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: DesignTokens.Space.s2) {
                    Text("\(severityLabel) · \(hint.title)")
                        .font(DesignTokens.font(.section))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(hint.basisLabel)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                }
                Text(hint.message)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(hint.explanation)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DesignTokens.Space.s2) {
                    Button("Show details") { model.showQualityHintDetails() }
                        .buttonStyle(DSButtonStyle(kind: .quiet))
                        .accessibilityIdentifier(WX.qualityHintDetails)
                        .help("Open the Diagnostics tab for the engine code and message")
                    Button("Dismiss") { model.dismissQualityHint() }
                        .buttonStyle(DSButtonStyle(kind: .quiet))
                        .accessibilityIdentifier(WX.qualityHintDismiss)
                }
            }
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s2)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .fill(palette.surfaceMuted)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(palette.border)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.qualityHint)
        .accessibilityLabel("\(severityLabel): \(hint.message) \(hint.basisLabel).")
    }
}

// MARK: - Learn more sheet

/// Sheet content for `ConceptCard.LearnMore`. `onClose` is injected so the sheet
/// can be hosted standalone by the evidence runner while production wires it to
/// `.sheet(item:)` (Close and Esc both dismiss it).
struct LearningLearnMoreSheet: View {
    let card: ConceptCard
    let onClose: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Space.s2) {
                Text(card.learnMore.title)
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                Spacer(minLength: 0)
                Text(card.title)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            }
            Text(card.learnMore.reference)
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textSecondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("ws.learning.sheet.reference")
            DividerLine()
            ScrollView {
                Text(card.learnMore.body)
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("ws.learning.sheet.body")
            HStack {
                Text("Reference is bundled with the app; nothing is downloaded.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Spacer(minLength: 0)
                Button("Close") { onClose() }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier(WX.learnMoreClose)
                    .help("Close the reference (Esc)")
            }
        }
        .padding(DesignTokens.Space.s5)
        .frame(minWidth: 440, idealWidth: 560, maxWidth: 640,
               minHeight: 320, idealHeight: 420, maxHeight: 560)
        .background(palette.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WX.learnMoreSheet)
        .accessibilityLabel(card.learnMore.title)
    }
}
