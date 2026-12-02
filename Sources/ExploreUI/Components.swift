// DataPrep Studio — Explore (P2): shared UI components.
//
// Every colour/type/spacing value comes from `DesignTokens` via the resolved
// `Palette`. Status is never colour-only: each chip/cell pairs its tint with an
// icon and a text label (tokens §3.8, state-inventory §6).

import SwiftUI
import Domain
import DataEngine

// MARK: - Chips

public enum ChipKind {
    case neutral
    case accent
    case warning
    case success
    case error
    case muted
}

public struct StatusChip: View {
    @Environment(\.palette) private var palette

    public let text: String
    public let kind: ChipKind
    public let icon: String?
    public let monospaced: Bool

    public init(_ text: String, kind: ChipKind = .neutral, icon: String? = nil, monospaced: Bool = false) {
        self.text = text
        self.kind = kind
        self.icon = icon
        self.monospaced = monospaced
    }

    private var foreground: Color {
        switch kind {
        case .neutral, .muted: return palette.textSecondary
        case .accent: return palette.accentText
        case .warning: return palette.warningText
        case .success: return palette.successText
        case .error: return palette.errorText
        }
    }

    private var background: Color {
        switch kind {
        case .neutral, .muted: return palette.surfaceMuted
        case .accent: return palette.accentMuted
        case .warning: return palette.tint(DesignTokens.warning)
        case .success: return palette.tint(DesignTokens.success)
        case .error: return palette.tint(DesignTokens.error)
        }
    }

    private var borderColor: Color {
        switch kind {
        case .accent: return palette.accent.opacity(0.55)
        case .warning: return palette.tintBorder(DesignTokens.warning, alpha: 0.45)
        case .success: return palette.tintBorder(DesignTokens.success, alpha: 0.45)
        case .error: return palette.tintBorder(DesignTokens.error, alpha: 0.45)
        default: return palette.border
        }
    }

    public var body: some View {
        HStack(spacing: DesignTokens.Space.s1) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(monospaced ? DesignTokens.font(.mono) : DesignTokens.font(.caption))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundColor(foreground)
        .padding(.horizontal, 6)
        .frame(height: 18)
        .background(Capsule().fill(background))
        .overlay(Capsule().strokeBorder(borderColor, lineWidth: 1))
    }
}

// MARK: - Buttons

public enum ButtonKind {
    case primary
    case secondary
    case quiet
    case destructive
    case icon
}

public struct DSButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    public let kind: ButtonKind
    public let height: CGFloat

    public init(kind: ButtonKind = .secondary, height: CGFloat = DesignTokens.Control.height) {
        self.kind = kind
        self.height = height
    }

    public func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let label = configuration.label
            .font(DesignTokens.font(.body))
            .lineLimit(1)
            .padding(.horizontal, kind == .icon ? 0 : DesignTokens.Space.s2)
            .frame(minWidth: kind == .icon ? DesignTokens.Control.minHitTarget : nil)
            // A9: interactive target is never smaller than 24×24.
            .frame(height: max(height, DesignTokens.Control.minHitTarget))
            .foregroundColor(isEnabled ? foreground : palette.textTertiary)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                    .fill(isEnabled ? background(pressed: pressed) : palette.surfaceMuted)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                    .strokeBorder(isEnabled ? borderColor : palette.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous))
            .opacity(isEnabled ? (pressed ? 0.82 : 1) : 1)

        return label
    }

    private var foreground: Color {
        switch kind {
        case .primary: return palette.accentContrast
        case .destructive: return palette.errorText
        case .quiet: return palette.textSecondary
        default: return palette.textPrimary
        }
    }

    private var borderColor: Color {
        switch kind {
        case .primary: return palette.accentControl
        case .quiet: return .clear
        case .destructive: return palette.tintBorder(DesignTokens.error, alpha: 0.45)
        default: return palette.border
        }
    }

    private func background(pressed: Bool) -> Color {
        switch kind {
        case .primary: return palette.accentControl.opacity(pressed ? 0.86 : 1)
        case .destructive: return palette.tint(DesignTokens.error, alpha: pressed ? 0.18 : 0.12)
        case .quiet: return pressed ? palette.accentMuted : .clear
        case .icon: return pressed ? palette.accentMuted : .clear
        default: return pressed ? palette.accentMuted : palette.surface
        }
    }
}

public struct IconButton: View {
    @Environment(\.palette) private var palette

    public let systemName: String
    public let help: String
    public let action: () -> Void
    public var isActive: Bool = false
    public var isDisabled: Bool = false

    public init(systemName: String, help: String, isActive: Bool = false, isDisabled: Bool = false, action: @escaping () -> Void) {
        self.systemName = systemName
        self.help = help
        self.isActive = isActive
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isActive ? palette.textPrimary : palette.textSecondary)
                .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                        .fill(isActive ? palette.accentMuted : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Banners

public enum BannerKind {
    case info
    case warning
    case error
    case success

    var icon: String {
        switch self {
        case .info: return "info.circle"
        case .warning: return "exclamationmark.triangle"
        case .error: return "xmark.octagon"
        case .success: return "checkmark.circle"
        }
    }
}

public struct InlineBanner<Actions: View>: View {
    @Environment(\.palette) private var palette

    public let kind: BannerKind
    public let title: String
    public let detail: String?
    private let actions: Actions

    public init(
        kind: BannerKind,
        title: String,
        detail: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.actions = actions()
    }

    private var tintToken: ColorToken {
        switch kind {
        case .info: return DesignTokens.accent
        case .warning: return DesignTokens.warning
        case .error: return DesignTokens.error
        case .success: return DesignTokens.success
        }
    }

    private var textColor: Color {
        switch kind {
        case .info: return palette.textSecondary
        case .warning: return palette.warningText
        case .error: return palette.errorText
        case .success: return palette.successText
        }
    }

    public var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
            Image(systemName: kind.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(textColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DesignTokens.Space.s2)
            actions
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s2)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .fill(palette.tint(tintToken))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(palette.tintBorder(tintToken), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}

public extension InlineBanner where Actions == EmptyView {
    init(kind: BannerKind, title: String, detail: String? = nil) {
        self.init(kind: kind, title: title, detail: detail) { EmptyView() }
    }
}

// MARK: - Form primitives

public struct FieldLabel: View {
    @Environment(\.palette) private var palette

    public let text: String
    public let required: Bool
    public let badge: String?
    public let badgeKind: ChipKind

    public init(_ text: String, required: Bool = false, badge: String? = nil, badgeKind: ChipKind = .muted) {
        self.text = text
        self.required = required
        self.badge = badge
        self.badgeKind = badgeKind
    }

    public var body: some View {
        HStack(spacing: DesignTokens.Space.s1) {
            Text(text)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            if required {
                Text("required")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            }
            if let badge {
                StatusChip(badge, kind: badgeKind)
            }
        }
    }
}

public struct FormRow<Content: View>: View {
    @Environment(\.palette) private var palette

    public let label: String
    public let required: Bool
    public let hint: String?
    public let error: String?
    private let content: Content

    public init(
        label: String,
        required: Bool = false,
        hint: String? = nil,
        error: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.label = label
        self.required = required
        self.hint = hint
        self.error = error
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            FieldLabel(label, required: required)
            content
            if let error {
                Text(error)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.errorText)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let hint {
                Text(hint)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

public struct FieldSurface<Content: View>: View {
    @Environment(\.palette) private var palette

    public var height: CGFloat
    private let content: Content

    public init(height: CGFloat = DesignTokens.Control.height, @ViewBuilder content: () -> Content) {
        self.height = height
        self.content = content()
    }

    public var body: some View {
        content
            .font(DesignTokens.font(.body))
            .padding(.horizontal, 6)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
    }
}

public struct RadioRow: View {
    @Environment(\.palette) private var palette

    public let title: String
    public let detail: String
    public let selected: Bool
    public let action: () -> Void

    public init(title: String, detail: String, selected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.selected = selected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 12))
                    .foregroundColor(selected ? palette.accent : palette.textSecondary)
                    .frame(width: 14, height: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                    Text(detail)
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(title). \(detail)")
    }
}

public struct DividerLine: View {
    @Environment(\.palette) private var palette

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(palette.border)
            .frame(height: 1)
    }
}

public struct KeyValueRow: View {
    @Environment(\.palette) private var palette

    public let key: String
    public let value: String
    public var mono: Bool = false

    public init(_ key: String, _ value: String, mono: Bool = false) {
        self.key = key
        self.value = value
        self.mono = mono
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Space.s2) {
            Text(key)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Spacer(minLength: DesignTokens.Space.s2)
            Text(value)
                .font(mono ? DesignTokens.font(.mono) : DesignTokens.font(.body))
                .monospacedDigit()
                .foregroundColor(palette.textPrimary)
                .multilineTextAlignment(.trailing)
                .lineLimit(3)
        }
    }
}

// MARK: - Meters

public struct MiniMeter: View {
    @Environment(\.palette) private var palette

    public let fraction: Double
    public let isOverBudget: Bool

    public init(fraction: Double, isOverBudget: Bool = false) {
        self.fraction = fraction
        self.isOverBudget = isOverBudget
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.surfaceMuted)
                Capsule()
                    .fill(isOverBudget ? palette.warning : palette.accent)
                    .frame(width: max(2, proxy.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 4)
        .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

public struct ProgressBar: View {
    @Environment(\.palette) private var palette

    public let fraction: Double

    public init(fraction: Double) {
        self.fraction = fraction
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(palette.surfaceMuted)
                RoundedRectangle(cornerRadius: 2)
                    .fill(palette.accent)
                    .frame(width: max(0, proxy.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

// MARK: - Cell statuses (null / empty / invalid are never collapsed)

public struct CellStatusView: View {
    @Environment(\.palette) private var palette

    public let cell: PreviewCell
    public let type: ColumnType
    public let isFocused: Bool
    /// Demo-only focus ring for screenshot evidence (A2). Never set in app flow.
    public let showFocusRing: Bool

    public init(cell: PreviewCell, type: ColumnType, isFocused: Bool = false, showFocusRing: Bool = false) {
        self.cell = cell
        self.type = type
        self.isFocused = isFocused
        self.showFocusRing = showFocusRing
    }

    public var body: some View {
        content
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: alignment)
            .contentShape(Rectangle())
            .focusRing(palette, isActive: showFocusRing, radius: 3)
    }

    private var alignment: Alignment {
        type.isNumeric ? .trailing : .leading
    }

    @ViewBuilder
    private var content: some View {
        switch cell {
        case .value(let text):
            Text(Formatters.cellText(text, type: type))
                .font(type.prefersMonospacedDigits ? DesignTokens.font(.mono) : DesignTokens.font(.body))
                .monospacedDigit()
                .foregroundColor(palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
        case .emptyString:
            Text("\"\"")
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textSecondary)
                .padding(.horizontal, 4)
                .frame(height: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
                .accessibilityLabel("empty string")
        case .null:
            HStack(spacing: 3) {
                Image(systemName: "circle.slash")
                    .font(.system(size: 9, weight: .medium))
                Text("NULL")
                    .font(DesignTokens.font(.caption))
            }
            .foregroundColor(palette.textSecondary)
            .padding(.horizontal, 4)
            .frame(height: 18)
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(palette.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            )
            .accessibilityLabel("null")
        case .invalid(let original):
            HStack(spacing: 3) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 9, weight: .medium))
                Text(original.isEmpty ? "<invalid>" : original)
                    .font(DesignTokens.font(.caption))
                    .lineLimit(1)
            }
            .foregroundColor(palette.errorText)
            .padding(.horizontal, 4)
            .frame(height: 18)
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(palette.errorText, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            )
            .accessibilityLabel("invalid, original \(original.isEmpty ? "<invalid>" : original)")
        }
    }
}

// MARK: - Section heading

public struct SectionHeading: View {
    @Environment(\.palette) private var palette

    public let title: String
    public let badge: String?

    public init(_ title: String, badge: String? = nil) {
        self.title = title
        self.badge = badge
    }

    public var body: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Text(title)
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textPrimary)
            if let badge {
                StatusChip(badge, kind: .neutral, monospaced: true)
            }
        }
    }
}

// MARK: - Wrapping layout (toolbar rows wrap instead of clipping, as the CSS
// `flex-wrap` does in the FROZEN wireframes)

public struct FlowLayout: Layout {
    public var spacing: CGFloat
    public var lineSpacing: CGFloat

    public init(spacing: CGFloat = 6, lineSpacing: CGFloat = 6) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                widestRow = max(widestRow, x - spacing)
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        widestRow = max(widestRow, x - spacing)
        return CGSize(width: proposal.width ?? widestRow, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.minX + maxWidth {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
