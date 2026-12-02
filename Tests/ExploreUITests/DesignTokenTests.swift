// DataPrep Studio — Explore (P2) tests: design tokens + measured contrast.
// Evidence for A7 (AA contrast) and for "no new colours outside the FROZEN
// token table".

import XCTest
import SwiftUI
@testable import ExploreUI

final class DesignTokenTests: XCTestCase {

    func testFrozenHexValuesAreUsed() {
        XCTAssertEqual(DesignTokens.background.light, "#ECECEC")
        XCTAssertEqual(DesignTokens.background.dark, "#1E1E1E")
        XCTAssertEqual(DesignTokens.surface.light, "#FFFFFF")
        XCTAssertEqual(DesignTokens.surface.dark, "#262626")
        XCTAssertEqual(DesignTokens.surfaceMuted.light, "#F5F5F5")
        XCTAssertEqual(DesignTokens.surfaceMuted.dark, "#333333")
        XCTAssertEqual(DesignTokens.border.light, "#D9D9D9")
        XCTAssertEqual(DesignTokens.border.dark, "#3A3A3A")
        // Re-freeze #3 values.
        XCTAssertEqual(DesignTokens.textSecondary.light, "#5F5F64")
        XCTAssertEqual(DesignTokens.successText.light, "#1A6B2B")
        XCTAssertEqual(DesignTokens.accentText.dark, "#5CB0FF")
    }

    func testContrastPairsMeetAA() {
        for scheme in [ColorScheme.light, .dark] {
            let palette = Palette(scheme: scheme)
            let pairs: [(String, Double)] = [
                ("text-primary/surface", palette.contrast(DesignTokens.textPrimary, over: DesignTokens.surface)),
                ("text-secondary/surface", palette.contrast(DesignTokens.textSecondary, over: DesignTokens.surface)),
                ("text-secondary/surface-muted", palette.contrast(DesignTokens.textSecondary, over: DesignTokens.surfaceMuted)),
                ("accent-text/surface-muted", palette.contrast(DesignTokens.accentText, over: DesignTokens.surfaceMuted)),
                ("accent-text/surface", palette.contrast(DesignTokens.accentText, over: DesignTokens.surface)),
                ("white/accent-control", palette.contrast(DesignTokens.accentContrast, over: DesignTokens.accentControl)),
                ("success-text/success-tint", palette.contrastOnTint(DesignTokens.successText, tint: DesignTokens.success)),
                ("warning-text/warning-tint", palette.contrastOnTint(DesignTokens.warningText, tint: DesignTokens.warning)),
                ("error-text/error-tint", palette.contrastOnTint(DesignTokens.errorText, tint: DesignTokens.error)),
                ("text-secondary/selection", palette.contrastOnTint(DesignTokens.textSecondary, tint: DesignTokens.accent)),
                ("accent-text/selection", palette.contrastOnTint(DesignTokens.accentText, tint: DesignTokens.accent)),
            ]
            for (name, ratio) in pairs {
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name) in \(scheme) is \(ratio):1")
            }
        }
    }

    func testTextTertiaryIsDocumentedOutOfAA() {
        // tokens.md: text-tertiary is placeholder/disabled only, never meaningful text.
        let light = Palette(scheme: .light)
        XCTAssertLessThan(light.contrast(DesignTokens.textTertiary, over: DesignTokens.surface), 4.5)
    }

    func testAccentMutedUsesTokenAlpha() {
        let light = Palette(scheme: .light)
        let dark = Palette(scheme: .dark)
        XCTAssertEqual(light.accentMuted, DesignTokens.accent.color(for: .light).opacity(0.12))
        XCTAssertEqual(dark.accentMuted, DesignTokens.accent.color(for: .dark).opacity(0.22))
    }

    func testTypeScaleHasOnlyFrozenRoles() {
        // Compile-level: no extra roles exist; values are the frozen px sizes.
        XCTAssertEqual(DesignTokens.Control.toolbarHeight, 52)
        XCTAssertEqual(DesignTokens.Control.sidebarWidth, 240)
        XCTAssertEqual(DesignTokens.Control.inspectorWidth, 320)
        XCTAssertEqual(DesignTokens.Control.tableRowHeight, 28)
        XCTAssertEqual(DesignTokens.Control.minWindow, CGSize(width: 1100, height: 700))
        XCTAssertEqual(DesignTokens.Control.designWindow, CGSize(width: 1280, height: 820))
        XCTAssertEqual(DesignTokens.Sheet.importSize, CGSize(width: 920, height: 668))
        XCTAssertEqual(DesignTokens.Sheet.exportSize, CGSize(width: 720, height: 660))
        XCTAssertEqual(DesignTokens.Space.s1, 4)
        XCTAssertEqual(DesignTokens.Space.s6, 32)
        XCTAssertEqual(DesignTokens.Radius.panel, 10)
    }
}
