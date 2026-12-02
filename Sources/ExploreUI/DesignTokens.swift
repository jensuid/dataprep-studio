// DataPrep Studio — Explore (P2): FROZEN design tokens as SwiftUI values.
//
// Contract: docs/design/tokens.md (FROZEN 2026-11-30, re-freeze #3) and
// docs/design/explore/token-mapping.md (FROZEN 2026-12-02).
//
// Views MUST NOT hard-code colours, type sizes, spacing or radii. Everything
// comes from `DesignTokens` / `Theme` below. The hex values are exactly the
// FROZEN token values (tokens.md §1), kept as strings so the same table can be
// used for WCAG contrast evidence in tests (A7).
//
// The palette is explicit instead of NSColor dynamic colours so light and dark
// render identically in-app, in ImageRenderer snapshots, and in tests.

import SwiftUI
import AppKit

// MARK: - Colour tokens

/// One colour token: the FROZEN hex values for light and dark plus a resolver.
public struct ColorToken: Equatable, Sendable {
    public let light: String
    public let dark: String

    public init(_ light: String, _ dark: String) {
        self.light = light
        self.dark = dark
    }

    public func color(for scheme: ColorScheme) -> Color {
        Color(hex: scheme == .dark ? dark : light)
    }

    public func rgb(for scheme: ColorScheme) -> RGB {
        RGB(hex: scheme == .dark ? dark : light)
    }
}

/// sRGB components, kept for contrast measurement (WCAG 2.1 relative luminance).
public struct RGB: Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    public init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        if text.count == 8 {
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
        } else {
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
        }
    }

    /// WCAG 2.1 relative luminance.
    public var relativeLuminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// WCAG contrast ratio between two opaque colours (1...21).
    public func contrastRatio(against other: RGB) -> Double {
        let a = relativeLuminance
        let b = other.relativeLuminance
        let lighter = max(a, b)
        let darker = min(a, b)
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Composite `self` at `alpha` over an opaque background (token tints).
    public func composited(over background: RGB, alpha: Double) -> RGB {
        RGB(
            r: r * alpha + background.r * (1 - alpha),
            g: g * alpha + background.g * (1 - alpha),
            b: b * alpha + background.b * (1 - alpha)
        )
    }
}

public extension Color {
    /// Colour from a FROZEN token hex value (`#RRGGBB` or `#RRGGBBAA`).
    init(hex: String) {
        self.init(rgb: RGB(hex: hex))
    }

    init(rgb: RGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }
}

// MARK: - Token table

public enum DesignTokens {

    // Colour — tokens.md §1 (FROZEN values; `*` items are re-freeze #3).
    public static let background = ColorToken("#ECECEC", "#1E1E1E")
    public static let surface = ColorToken("#FFFFFF", "#262626")
    public static let surfaceElevated = ColorToken("#FFFFFF", "#2C2C2C")
    public static let surfaceMuted = ColorToken("#F5F5F5", "#333333")
    public static let border = ColorToken("#D9D9D9", "#3A3A3A")
    public static let textPrimary = ColorToken("#1D1D1F", "#F2F2F2")
    public static let textSecondary = ColorToken("#5F5F64", "#A8A8AD")
    public static let textTertiary = ColorToken("#98989D", "#7C7C81")
    public static let accent = ColorToken("#007AFF", "#0A84FF")
    public static let accentText = ColorToken("#0062CC", "#5CB0FF")
    public static let accentControl = ColorToken("#0064D2", "#0069E0")
    public static let accentContrast = ColorToken("#FFFFFF", "#FFFFFF")
    public static let success = ColorToken("#34C759", "#30D158")
    public static let warning = ColorToken("#FF9500", "#FF9F0A")
    public static let error = ColorToken("#FF3B30", "#FF453A")
    public static let successText = ColorToken("#1A6B2B", "#7BE39A")
    public static let warningText = ColorToken("#8F5200", "#FFC46E")
    public static let errorText = ColorToken("#C21F14", "#FF8F88")
    // Chart palette §7 — one series only in Explore (`topDistribution`).
    public static let chart1 = ColorToken("#0A84FF", "#409CFF")

    /// `color/accent-muted`: accent at 12% (light) / 22% (dark) over surface.
    public static let accentMutedAlpha: Double = 0.12
    public static let accentMutedAlphaDark: Double = 0.22

    // Typography — tokens.md §4 (no other product sizes).
    public enum TypeRole {
        case title          // 16 / semibold
        case section        // 13 / semibold
        case body           // 13 / regular
        case caption        // 11 / regular
        case mono           // 12 / regular monospaced
    }

    public static func font(_ role: TypeRole) -> Font {
        switch role {
        case .title: return .system(size: 16, weight: .semibold)
        case .section: return .system(size: 13, weight: .semibold)
        case .body: return .system(size: 13)
        case .caption: return .system(size: 11)
        case .mono: return .system(size: 12, design: .monospaced)
        }
    }

    // Spacing — tokens.md §5.
    public enum Space {
        public static let s1: CGFloat = 4
        public static let s2: CGFloat = 8
        public static let s3: CGFloat = 12
        public static let s4: CGFloat = 16
        public static let s5: CGFloat = 24
        public static let s6: CGFloat = 32
    }

    // Radius — tokens.md §5.
    public enum Radius {
        public static let control: CGFloat = 4
        public static let card: CGFloat = 6
        public static let panel: CGFloat = 10
        public static let pill: CGFloat = 999
    }

    // Controls — tokens.md §6.
    public enum Control {
        public static let height: CGFloat = 22
        public static let sheetActionHeight: CGFloat = 28
        public static let toolbarHeight: CGFloat = 52
        public static let minWindow = CGSize(width: 1100, height: 700)
        public static let designWindow = CGSize(width: 1280, height: 820)
        public static let sidebarWidth: CGFloat = 240
        public static let inspectorWidth: CGFloat = 320
        public static let tableRowHeight: CGFloat = 28
        public static let tableHeaderHeight: CGFloat = 30
        public static let minHitTarget: CGFloat = 24
    }

    public enum Sheet {
        public static let importSize = CGSize(width: 920, height: 668)
        public static let exportSize = CGSize(width: 720, height: 660)
    }

    // Layout measurements taken from the FROZEN wireframes W4/W4b.
    public enum Preview {
        public static let pageSize = 100
        public static let previewRowLimit = 5_000
        public static let searchDebounceMilliseconds = 250
    }
}

// MARK: - Theme (light/dark)

/// Resolved palette for the current `colorScheme`.
public struct Palette {
    public let scheme: ColorScheme

    public init(scheme: ColorScheme) {
        self.scheme = scheme
    }

    public func color(_ token: ColorToken) -> Color { token.color(for: scheme) }
    public func rgb(_ token: ColorToken) -> RGB { token.rgb(for: scheme) }

    public var background: Color { color(DesignTokens.background) }
    public var surface: Color { color(DesignTokens.surface) }
    public var surfaceElevated: Color { color(DesignTokens.surfaceElevated) }
    public var surfaceMuted: Color { color(DesignTokens.surfaceMuted) }
    public var border: Color { color(DesignTokens.border) }
    public var textPrimary: Color { color(DesignTokens.textPrimary) }
    public var textSecondary: Color { color(DesignTokens.textSecondary) }
    public var textTertiary: Color { color(DesignTokens.textTertiary) }
    public var accent: Color { color(DesignTokens.accent) }
    public var accentText: Color { color(DesignTokens.accentText) }
    public var accentControl: Color { color(DesignTokens.accentControl) }
    public var accentContrast: Color { color(DesignTokens.accentContrast) }
    public var success: Color { color(DesignTokens.success) }
    public var warning: Color { color(DesignTokens.warning) }
    public var error: Color { color(DesignTokens.error) }
    public var successText: Color { color(DesignTokens.successText) }
    public var warningText: Color { color(DesignTokens.warningText) }
    public var errorText: Color { color(DesignTokens.errorText) }
    public var chart1: Color { color(DesignTokens.chart1) }

    /// `color/accent-muted` — a translucent fill computed from the accent token
    /// itself (never a new colour literal).
    public var accentMuted: Color {
        let alpha = scheme == .dark
            ? DesignTokens.accentMutedAlphaDark
            : DesignTokens.accentMutedAlpha
        return color(DesignTokens.accent).opacity(alpha)
    }

    /// Tint of a semantic *dot/icon* colour (success/warning/error) at 12%,
    /// as specified by token-mapping.md for banners/chips.
    public func tint(_ token: ColorToken, alpha: Double = 0.12) -> Color {
        color(token).opacity(alpha)
    }

    /// Border tint used by banners (35%) and destructive controls (45%).
    public func tintBorder(_ token: ColorToken, alpha: Double = 0.35) -> Color {
        color(token).opacity(alpha)
    }

    /// Measured contrast of a text token over an opaque surface token.
    public func contrast(_ foreground: ColorToken, over background: ColorToken) -> Double {
        rgb(foreground).contrastRatio(against: rgb(background))
    }

    /// Measured contrast of a text token over a 12% tint of `tintToken` on `surface`.
    public func contrastOnTint(_ foreground: ColorToken, tint tintToken: ColorToken) -> Double {
        let base = rgb(DesignTokens.surface)
        let composited = rgb(tintToken).composited(over: base, alpha: 0.12)
        return rgb(foreground).contrastRatio(against: composited)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Palette(scheme: .light)
}

public extension EnvironmentValues {
    var palette: Palette {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

// MARK: - Shared view modifiers

public extension View {
    /// Panel surface + 1px border used by every region (FROZEN shell).
    func panelSurface(_ palette: Palette, radius: CGFloat = 0) -> some View {
        self
            .background(palette.surface)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
    }

    /// Focus-ring contract: 2px accent, 1px offset (tokens §6). Rendered as an
    /// overlay because `focusEffectDisabled()` is not available on macOS 13.
    func focusRing(_ palette: Palette, isActive: Bool, radius: CGFloat = DesignTokens.Radius.control) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(palette.accent, lineWidth: isActive ? 2 : 0)
                .padding(isActive ? -3 : 0)
                .allowsHitTesting(false)
        )
    }
}
