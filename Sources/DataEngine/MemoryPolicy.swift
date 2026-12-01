// DataPrep Studio — Data Engine (P2): memory footprint estimation.
// Estimates are policy inputs for budget/LRU eviction (spec §5.6), not a
// measured RAM guarantee.

import Foundation
import TabularData

enum MemoryEstimator {
    /// Estimated resident bytes for a typed frame plus the optional preserved
    /// source frame (all-string duplicate).
    static func estimateBytes(frame: DataFrame, sourceFrame: DataFrame? = nil) -> Int {
        var total = 64 + columnBytes(frame: frame)
        if let sourceFrame {
            total += 64 + columnBytes(frame: sourceFrame)
        }
        return total
    }

    private static func columnBytes(frame: DataFrame) -> Int {
        let rows = frame.rows.count
        var total = 0
        for name in frame.columns.map(\.name) {
            total += 64
            let column = frame[name]
            if column.wrappedElementType == Int.self
                || column.wrappedElementType == Double.self
                || column.wrappedElementType == Date.self {
                total += rows * 8
            } else if column.wrappedElementType == Bool.self {
                total += rows
            } else if column.wrappedElementType == String.self {
                let strings = frame[name, String.self]
                var textBytes = 0
                for index in 0..<rows {
                    textBytes += strings[index]?.utf8.count ?? 0
                }
                total += rows * 16 + textBytes
            } else {
                total += rows * 16
            }
        }
        return total
    }
}
