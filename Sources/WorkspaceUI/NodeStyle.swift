// DataPrep Studio — Workspace (P3): node-type and execution-status visual table.
//
// Single source of truth for node colours, SF Symbols and labels. Values are
// exactly docs/design/tokens.md §2–§3 (FROZEN); `union`'s symbol was verified
// on macOS 13 per rule A1 (`arrow.triangle.trianglepath` does not exist, so
// `arrow.triangle.branch` is the verified substitute; recorded in FROZEN.md).
// Views MUST NOT hard-code colours — they read this table through `Palette`.

import SwiftUI
import Domain
import ExploreUI

public struct NodeStyle: Equatable, Sendable {
    public let kind: NodeKind
    public let light: String
    public let dark: String
    public let symbol: String
    public let label: String
    public let purpose: String

    public var token: ColorToken { ColorToken(light, dark) }

    public func color(_ palette: Palette) -> Color { palette.color(token) }
}

public enum NodeStyles {
    public static let all: [NodeStyle] = [
        NodeStyle(kind: .input, light: "#30B0C7", dark: "#6AC4DC",
                  symbol: "arrow.down.to.line.compact", label: "Input",
                  purpose: "A source file loaded into the flow."),
        NodeStyle(kind: .filter, light: "#FF9500", dark: "#FF9F0A",
                  symbol: "line.3.horizontal.decrease.circle", label: "Filter Rows",
                  purpose: "Keep only rows that match a condition."),
        NodeStyle(kind: .selectColumns, light: "#AF52DE", dark: "#BF5AF2",
                  symbol: "tablecells", label: "Select / Remove Columns",
                  purpose: "Choose which columns continue downstream."),
        NodeStyle(kind: .stringCleanup, light: "#00C7BE", dark: "#66E0DA",
                  symbol: "textformat", label: "Clean Strings",
                  purpose: "Trim, collapse whitespace, or change case."),
        NodeStyle(kind: .nullHandling, light: "#FFCC00", dark: "#FFD60A",
                  symbol: "circle.slash", label: "Handle Nulls",
                  purpose: "Keep, replace, or drop NULL values."),
        NodeStyle(kind: .dedupe, light: "#5E5CE6", dark: "#7D7AFF",
                  symbol: "square.on.square", label: "Deduplicate",
                  purpose: "Remove duplicate rows, keeping the first or last."),
        NodeStyle(kind: .typeConversion, light: "#FF2D55", dark: "#FF375F",
                  symbol: "arrow.2.squarepath", label: "Convert Type",
                  purpose: "Convert a column to string, number, boolean, or date."),
        NodeStyle(kind: .splitColumn, light: "#A2845E", dark: "#AC8E68",
                  symbol: "rectangle.split.2x1", label: "Split Column",
                  purpose: "Split one text column into several by a delimiter."),
        NodeStyle(kind: .join, light: "#32ADE6", dark: "#64D2FF",
                  symbol: "arrow.triangle.merge", label: "Join",
                  purpose: "Combine two inputs on matching key columns."),
        NodeStyle(kind: .union, light: "#41B7E8", dark: "#70D7FF",
                  symbol: "arrow.triangle.branch", label: "Union",
                  purpose: "Append compatible inputs, aligning columns by name."),
        NodeStyle(kind: .output, light: "#34C759", dark: "#30D158",
                  symbol: "arrow.down.right.and.arrow.up.left", label: "Output",
                  purpose: "Mark the final result of the flow."),
    ]

    public static func style(for kind: NodeKind) -> NodeStyle {
        all.first { $0.kind == kind }
            ?? NodeStyle(kind: kind, light: "#8E8E93", dark: "#8E8E93",
                         symbol: "questionmark.square", label: kind.rawValue,
                         purpose: "Unknown step.")
    }

    /// Steps offered by “Add Step”, grouped exactly as the design's menu.
    public static let addStepGroups: [(title: String, kinds: [NodeKind])] = [
        ("Clean", [.filter, .selectColumns, .stringCleanup, .nullHandling,
                   .dedupe, .typeConversion, .splitColumn]),
        ("Combine", [.join, .union]),
        ("Output", [.output]),
    ]
}

// MARK: - Execution status presentation

public struct NodeStatusStyle: Equatable, Sendable {
    public let status: NodeExecutionStatus
    public let symbol: String
    public let label: String
    /// Compact label for the 168pt node card; the full label stays in the
    /// outline, inspector and accessibility label.
    public let shortLabel: String
    /// Colour used for the dot/icon. `nil` means neutral (text-secondary).
    public let color: ColorToken?
    /// Colour used when the status is rendered as text/chip.
    public let textColor: ColorToken

    public var isWarningOrError: Bool {
        status == .failed || status == .succeededWithWarnings || status == .stale
    }
}

public enum NodeStatusStyles {
    public static let all: [NodeStatusStyle] = [
        NodeStatusStyle(status: .idle, symbol: "circle.dashed", label: "idle", shortLabel: "idle",
                        color: nil, textColor: DesignTokens.textSecondary),
        NodeStatusStyle(status: .queued, symbol: "clock", label: "queued", shortLabel: "queue",
                        color: DesignTokens.accent, textColor: DesignTokens.textSecondary),
        NodeStatusStyle(status: .running, symbol: "arrow.triangle.2.circlepath", label: "running", shortLabel: "run",
                        color: DesignTokens.accent, textColor: DesignTokens.textSecondary),
        NodeStatusStyle(status: .succeeded, symbol: "checkmark.circle.fill", label: "succeeded", shortLabel: "ok",
                        color: DesignTokens.success, textColor: DesignTokens.successText),
        NodeStatusStyle(status: .succeededWithWarnings, symbol: "exclamationmark.triangle.fill", label: "warnings", shortLabel: "warn",
                        color: DesignTokens.warning, textColor: DesignTokens.warningText),
        NodeStatusStyle(status: .failed, symbol: "xmark.octagon.fill", label: "failed", shortLabel: "fail",
                        color: DesignTokens.error, textColor: DesignTokens.errorText),
        NodeStatusStyle(status: .cancelled, symbol: "stop.circle", label: "cancelled", shortLabel: "cancel",
                        color: nil, textColor: DesignTokens.textSecondary),
        NodeStatusStyle(status: .stale, symbol: "arrow.clockwise", label: "stale", shortLabel: "stale",
                        color: DesignTokens.warning, textColor: DesignTokens.warningText),
        NodeStatusStyle(status: .disabled, symbol: "circle.slash", label: "disabled", shortLabel: "off",
                        color: nil, textColor: DesignTokens.textTertiary),
    ]

    public static func style(for status: NodeExecutionStatus) -> NodeStatusStyle {
        all.first { $0.status == status }
            ?? NodeStatusStyle(status: status, symbol: "questionmark.circle", label: status.rawValue, shortLabel: "?",
                               color: nil, textColor: DesignTokens.textSecondary)
    }
}
