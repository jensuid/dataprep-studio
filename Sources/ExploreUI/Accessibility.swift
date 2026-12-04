// DataPrep Studio — Explore (P2): accessibility identifiers and announcements.
// IDs follow the stable `EX-<AREA>-<NN>` scheme from prototype-hooks.md §1 so
// annotations, SwiftUI identifiers and UI tests agree.

import Foundation
import AppKit

public enum EX {
    // Shell
    public static let root = "EX-ROOT"
    public static let toolbar = "EX-TOOL"
    public static let toolbarAddData = "EX-TOOL-ADD-DATA"
    public static let toolbarExport = "EX-TOOL-EXPORT"
    public static let sidebar = "EX-SRC"
    public static let sidebarList = "EX-SRC-LIST"
    public static let sidebarCollapse = "EX-TOOL-COLLAPSE"
    public static let inspector = "EX-PRF"
    public static let statusBar = "EX-DS-STATUSBAR"

    // Import
    public static let importSheet = "EX-IMP"
    public static let importChoose = "EX-IMP-CHOOSE"
    public static let importDelimiter = "EX-IMP-DELIM"
    public static let importHeader = "EX-IMP-HEADER"
    public static let importEncoding = "EX-IMP-ENCODING"
    public static let importQuote = "EX-IMP-QUOTE"
    public static let importEscape = "EX-IMP-ESCAPE"
    public static let importDecimal = "EX-IMP-DECIMAL"
    public static let importThousands = "EX-IMP-THOUSANDS"
    public static let importDate = "EX-IMP-DATE"
    public static let importLocale = "EX-IMP-LOCALE"
    public static let importNullTokens = "EX-IMP-NULL-TOKENS"
    public static let importEmptyPolicy = "EX-IMP-EMPTY-POLICY"
    public static let importMalformed = "EX-IMP-MALFORMED"
    public static let importInvalidPolicy = "EX-IMP-INVALID-POLICY"
    public static let importScope = "EX-IMP-SCOPE"
    public static let importPreview = "EX-IMP-PREVIEW"
    public static let importUpdatePreview = "EX-IMP-UPDATE"
    public static let importLoadFull = "EX-IMP-LOAD-FULL"
    public static let importReport = "EX-IMP-REPORT"
    public static let importSniff = "EX-IMP-SNIFF"
    public static let importError = "EX-IMP-ERROR"
    public static let importTypes = "EX-IMP-TYPES"
    public static let importSample = "EX-IMP-SAMPLE"
    // JSON import variant (TASK-P5-008-UI; addendum-json a11y §4).
    public static let importStructure = "EX-IMP-STRUCTURE"
    public static let importJSONNullInfo = "EX-IMP-JSON-NULLINFO"
    public static let importDecoding = "EX-IMP-DECODING"

    // Preview
    public static let grid = "EX-PRV-GRID"
    public static let gridToolbar = "EX-PRV-TOOLBAR"
    public static let search = "EX-PRV-SEARCH"
    public static let columns = "EX-PRV-COLUMNS"
    public static let filter = "EX-PRV-FILTER"
    public static let sort = "EX-PRV-SORT"
    public static let page = "EX-PRV-PAGE"
    public static let empty = "EX-PRV-EMPTY"
    public static let query = "EX-PRV-QUERY"
    public static let clear = "EX-PRV-CLEAR"
    public static let cellDetail = "EX-PRV-CELL-DETAIL"

    // Profile / diagnostics
    public static let profileBasis = "EX-PRF-BASIS"
    public static let profileProgress = "EX-PRF-PROGRESS"
    public static let profileCancel = "EX-PRF-CANCEL"
    public static let profileRunFull = "EX-PRF-RUN"
    public static let profileRefresh = "EX-PRF-REFRESH"
    public static let profileColumn = "EX-PRF-COL"
    public static let profileTab = "EX-PRF-TAB"
    public static let diagnosticsTab = "EX-DIA-TAB"
    public static let diagnosticsEmpty = "EX-DIA-EMPTY"
    public static let diagnosticsReport = "EX-DIA-REPORT"

    // Export
    public static let exportSheet = "EX-EXP"
    public static let exportDestination = "EX-EXP-DEST"
    public static let exportDelimiter = "EX-EXP-DELIM"
    public static let exportEncoding = "EX-EXP-ENCODING"
    public static let exportQuote = "EX-EXP-QUOTE"
    public static let exportHeader = "EX-EXP-HEADER"
    public static let exportNull = "EX-EXP-NULL"
    public static let exportDate = "EX-EXP-DATE"
    public static let exportDecimal = "EX-EXP-DECIMAL"
    public static let exportValidate = "EX-EXP-VALIDATE"
    public static let exportFormat = "EX-EXP-FORMAT"
    public static let exportJSONValues = "EX-EXP-JSON-VALUES"
    public static let exportPrimary = "EX-EXP-PRIMARY"
    public static let exportReplace = "EX-EXP-REPLACE"
    public static let exportOverwriteConfirm = "EX-EXP-OVERWRITE-CONFIRM"
    public static let exportShow = "EX-EXP-SHOW"
    public static let exportSuccess = "EX-EXP-SUCCESS"

    // Dataset lifecycle
    public static let dsBanner = "EX-DS-BANNER"
    public static let dsReload = "EX-DS-RELOAD"
    public static let dsReimport = "EX-DS-REIMPORT"
    public static let dsRemove = "EX-DS-REMOVE"
    public static let sourcePin = "EX-SRC-PIN"
    public static let sourceEvict = "EX-SRC-EVICT"

    public static func sourceRow(_ id: UUID) -> String { "EX-SRC-ROW-\(id.uuidString)" }
    public static func previewRow(_ rowID: Int) -> String { "EX-PRV-ROW-\(rowID)" }
    public static func previewCell(rowID: Int, column: String) -> String { "EX-PRV-CELL-\(rowID)-\(column)" }
    public static func previewHeader(_ column: String) -> String { "EX-PRV-HEADER-\(column)" }
    public static func profileColumnRow(_ name: String) -> String { "EX-PRF-COL-\(name)" }
    public static func diagnosticItem(_ index: Int) -> String { "EX-DIA-ITEM-\(index)" }
    public static func importType(_ column: String) -> String { "EX-IMP-TYPE-\(column)" }
}

public enum AccessibilityAnnouncer {
    /// Evidence hook: set by snapshot/audit runners and tests to record exactly
    /// what was announced without depending on a running app. Never set in the
    /// shipping app flow.
    public static var recorder: ((String, NSAccessibilityPriorityLevel) -> Void)?

    /// Polite live announcement. Never steals focus; No-op outside a running app
    /// (for example when rendering snapshots offscreen).
    public static func announce(_ message: String) {
        post(message, priority: .medium)
    }

    /// Assertive announcement for failures that must interrupt (P5 load error).
    public static func announceAssertive(_ message: String) {
        post(message, priority: .high)
    }

    private static func post(_ message: String,
                             priority: NSAccessibilityPriorityLevel) {
        recorder?(message, priority)
        let application = NSApplication.shared
        guard application.isRunning, let window = application.mainWindow else { return }
        NSAccessibility.post(
            element: window,
            notification: .announcementRequested,
            userInfo: [
                NSAccessibility.NotificationUserInfoKey.announcement: message,
                .priority: priority.rawValue,
            ]
        )
    }
}
