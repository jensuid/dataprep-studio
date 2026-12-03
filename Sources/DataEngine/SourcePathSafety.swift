// DataPrep Studio — source-path safety (TASK-P4-009).
//
// Export must never write over an original source, including when the caller
// reaches `CSVExport` directly or when the destination is a hardlink / a
// case-variant path on a case-insensitive volume. Validation of the path is a
// preflight; the write itself is an atomic rename, so a directory can never be
// silently replaced by a file.
//
// Known residual threat model (documented, not hidden): a hostile process can
// swap the file between the preflight and the rename. The app is not a
// multi-user server and C-2 ships without a sandbox/notarization; this hardening
// closes accidental data loss (hardlinks, case variants, directories), not an
// active same-UID attacker.

import Foundation

public enum SourcePathSafety {

    struct FileIdentity: Hashable {
        let volume: String
        let file: String
    }

    /// Canonical path with symlinks resolved.
    public static func canonical(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// True when two URLs refer to the same file. Checks the canonical path
    /// case-insensitively (APFS is case-insensitive by default) and then the
    /// filesystem identity (volume + file ID), which also catches hardlinks.
    public static func sameFile(_ lhs: URL, _ rhs: URL) -> Bool {
        let left = canonical(lhs)
        let right = canonical(rhs)
        if left.path.caseInsensitiveCompare(right.path) == .orderedSame {
            return true
        }
        if let a = identity(of: left), let b = identity(of: right), a == b {
            return true
        }
        return false
    }

    /// True when any protected URL refers to `destination`.
    public static func isProtected(_ destination: URL, by protectedURLs: [URL]) -> Bool {
        protectedURLs.contains { sameFile($0, destination) }
    }

    static func identity(of url: URL) -> FileIdentity? {
        guard let values = try? url.resourceValues(forKeys: [
            .fileResourceIdentifierKey, .volumeIdentifierKey,
        ]) else { return nil }
        guard let file = values.fileResourceIdentifier,
              let volume = values.volumeIdentifier else { return nil }
        return FileIdentity(volume: String(describing: volume),
                            file: String(describing: file))
    }
}
