//
//  ArchiveSafetyValidator.swift
//  VexSign
//
//  Validates untrusted ZIP metadata before archive extraction runs. ZIP
//  archives can contain traversal paths, symlinks or extreme expansion ratios;
//  rejecting those entries before extraction prevents them from writing
//  outside the intended workspace.
//
//  One validation is not a guarantee for the whole extraction. `IPAExtractor`
//  re-checks each entry immediately before writing it, because the destination is
//  mutable: a symlink created between the archive-wide pass and a write would
//  otherwise redirect that write out of the workspace.
//

import Foundation
import ZIPFoundation
import NimbleExtensions

struct ArchiveSafetyValidator {
    enum ValidationError: LocalizedError {
        case unreadable
        case absolutePath(String)
        case traversalPath(String)
        case symbolicLink(String)
        case duplicateEntry(String)
        case tooManyEntries
        case tooLarge
        /// One entry expands far beyond what its compressed size can plausibly account for.
        case suspiciousCompression(String)
        /// A path with more components than any real bundle uses.
        case excessiveDepth(String)
        /// A later entry claims a path that an earlier entry only implies as a directory.
        ///
        /// `Payload/App.app/Info.plist` implies `Payload/App.app` is a directory; a second
        /// entry that says it is a file cannot be honoured on a real filesystem, and which
        /// one wins depends on the extractor. That ambiguity is rejected up front.
        case pathTypeConflict(String)

        var errorDescription: String? {
            switch self {
            case .unreadable:
                return .localized("This archive could not be inspected safely.")
            case .duplicateEntry(let path):
                return .localized("The archive contains conflicting entries for the same path: %@", arguments: path)
            case .absolutePath(let path):
                return .localized("The archive contains an unsafe absolute path: %@", arguments: path)
            case .traversalPath(let path):
                return .localized("The archive contains an unsafe path: %@", arguments: path)
            case .symbolicLink(let path):
                return .localized("The archive contains an unsupported symbolic link: %@", arguments: path)
            case .tooManyEntries:
                return .localized("The archive contains too many files to extract safely.")
            case .tooLarge:
                return .localized("The archive expands beyond the safe extraction limit.")
            case .suspiciousCompression(let path):
                return .localized("The archive contains an entry that expands too far for its compressed size: %@", arguments: path)
            case .excessiveDepth(let path):
                return .localized("The archive contains a path nested deeper than any application bundle: %@", arguments: path)
            case .pathTypeConflict(let path):
                return .localized("The archive uses the same path as both a file and a folder: %@", arguments: path)
            }
        }
    }

    /// The bounds a single archive must stay inside.
    ///
    /// Generous for real IPA files and deliberately explicit, so a test can prove each bound is
    /// enforced without generating a multi-gigabyte fixture. They are advisory only in one
    /// direction: lowering them never permits extraction, raising them is never done implicitly.
    struct Limits: Equatable {
        /// Entries in the central directory.
        var maxEntries = 50_000
        /// Sum of every entry's declared uncompressed size.
        var maxExpandedBytes: UInt64 = 8 * 1024 * 1024 * 1024
        /// A single entry's declared uncompressed size.
        var maxEntryBytes: UInt64 = 4 * 1024 * 1024 * 1024
        /// Components in a path, counting the file name.
        var maxDepth = 64
        /// Expanded-to-compressed ratio tolerated for one large entry.
        var maxCompressionRatio = 200.0
        /// Entries below this size are exempt from the ratio bound: tiny compressible files
        /// (plists, zero-byte placeholders) legitimately reach high ratios.
        var ratioFloorBytes: UInt64 = 64 * 1024 * 1024

        static let `default` = Limits()

        /// A bomb is a *large* expansion from a *small* file, not a well-compressed one.
        func exceedsRatio(expanded: UInt64, compressed: UInt64) -> Bool {
            guard expanded >= ratioFloorBytes, compressed > 0 else { return false }
            return Double(expanded) / Double(compressed) > maxCompressionRatio
        }
    }

    struct ValidatedZIP {
        let archive: Archive
        let paths: [String]
        let uncompressedBytes: UInt64
    }

    @discardableResult
    static func validate(_ archiveURL: URL, destination: URL? = nil, limits: Limits = .default,
                         useUnicodePaths: Bool = false, checkpoint: () throws -> Void = {}) throws -> ValidatedZIP {
        try checkpoint()
        let archive: Archive
        do {
            archive = try Archive(url: archiveURL, accessMode: .read)
        } catch {
            throw ValidationError.unreadable
        }

        var records = try ZIPPathRecords(archiveURL, maxEntries: limits.maxEntries)
        let root = destination ?? archiveURL.deletingLastPathComponent()
        var paths: [String] = []
        var pathBytes = 0
        var uncompressedBytes: UInt64 = 0
        var claimed = Set<String>(), primaryClaimed = Set<String>()
        var implied = ImpliedDirectories(), primaryImplied = ImpliedDirectories()

        func claim(_ raw: String, type: Entry.EntryType, names: inout Set<String>,
                   directories: inout ImpliedDirectories) throws -> String {
            let path = raw.replacingOccurrences(of: "\\", with: "/")
            if path.utf8.first == 47 || path.utf8.first == 126 { throw ValidationError.absolutePath(path) }
            guard !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
                throw ValidationError.traversalPath(path)
            }
            let components = normalizedComponents(path)
            guard !components.contains(where: { $0 == ".." }) else { throw ValidationError.traversalPath(path) }
            guard components.count <= limits.maxDepth else { throw ValidationError.excessiveDepth(path) }
            guard !components.isEmpty else {
                if type != .directory { throw ValidationError.traversalPath(path) }
                return ""
            }
            let relative = components.joined(separator: "/")
            try validateDuplicate(relative, in: &names)
            try validateDestination(relativePath: relative, root: root)
            try validateImpliedDirectories(relativePath: relative, isDirectory: type == .directory, in: &directories)
            return relative
        }

        for entry in archive {
            try checkpoint()
            guard paths.count < records.count else { throw ValidationError.unreadable }
            let resolved = try records.next(entry)
            if !useUnicodePaths, !resolved.utf8.elementsEqual(entry.path.utf8) {
                // Callers using ZIPFoundation directly cannot extract an alternate
                // path they won't use. Only the path-aware wrapper can admit it.
                throw ValidationError.unreadable
            }
            if entry.type == .symlink { throw ValidationError.symbolicLink(resolved) }
            let nameBytes = max(entry.path.utf8.count, resolved.utf8.count)
            guard nameBytes <= 32 * 1024 * 1024 - pathBytes,
                  entry.uncompressedSize <= limits.maxEntryBytes,
                  entry.uncompressedSize <= limits.maxExpandedBytes - min(uncompressedBytes, limits.maxExpandedBytes) else {
                throw ValidationError.tooLarge
            }
            guard !limits.exceedsRatio(expanded: entry.uncompressedSize, compressed: entry.compressedSize) else {
                throw ValidationError.suspiciousCompression(resolved)
            }
            pathBytes += nameBytes
            uncompressedBytes += entry.uncompressedSize

            if useUnicodePaths {
                _ = try claim(entry.path, type: entry.type, names: &primaryClaimed, directories: &primaryImplied)
            }
            paths.append(try claim(resolved, type: entry.type, names: &claimed, directories: &implied))
        }
        guard paths.count == records.count, records.isFinished else { throw ValidationError.unreadable }
        if destination != nil {
            try StoragePreflight.check(bytes: Int64(uncompressedBytes), copies: 1, at: root.deletingLastPathComponent())
        }
        return ValidatedZIP(archive: archive, paths: paths, uncompressedBytes: uncompressedBytes)
    }

    /// Rejects two entries that resolve to one output path.
    ///
    /// `IPAExtractor` already refuses these while writing, but it is not the only backend:
    /// `TweakExtractor` and `IPAWorkspace` extract the same validated archive with ZIPFoundation
    /// (and the framework's payload with SWCompression). The ZIP spec does not forbid two entries
    /// with one name, and a reader resolving a conflict by letting the *last* entry win would show
    /// one file to everything that inspects the bundle and write a different one over it during
    /// extraction. Deciding here puts the rule ahead of every backend instead of inside one of
    /// them.
    ///
    /// The comparison is case-insensitive because the destination filesystem is: APFS on iOS
    /// treats `Info.plist` and `info.plist` as the same file, so entries differing only in case
    /// collide exactly like identical ones. A directory entry and a file entry sharing a path
    /// collide too — the trailing separator is not part of the identity.
    ///
    /// Unicode normalization is part of the identity for the same reason. APFS stores names
    /// normalized and compares them that way, so an archive can ship `Café.app` twice — once
    /// precomposed (NFC) and once decomposed (NFD) — and the two spellings land on one file.
    /// Comparing the raw `String` values sees two distinct paths; the filesystem sees one.
    /// The key is therefore normalized to NFC before folding case.
    static func validateDuplicate(_ relativePath: String, in claimed: inout Set<String>) throws {
        guard let normalized = identityKey(relativePath) else {
            throw ValidationError.traversalPath(relativePath)
        }
        guard claimed.insert(normalized).inserted else {
            throw ValidationError.duplicateEntry(relativePath)
        }
    }

    /// Tracks whether a path has been used as a file or as a directory.
    ///
    /// `Payload/App.app/Info.plist` implies `payload/app.app` is a directory. If another entry
    /// declares `Payload/App.app` as a *file*, the archive is ambiguous: a real filesystem
    /// cannot hold both, and which entry wins depends on the backend (ZIPFoundation's
    /// `extract` and the streaming extractor resolve it differently). The archive is rejected
    /// instead of letting the extraction order decide what the inspected bundle becomes.
    ///
    /// Parents are recorded too, so the rule holds whichever of the two entries comes first.
    struct ImpliedDirectories {
        private var directories = Set<String>()
        private var files = Set<String>()

        mutating func claim(_ relativePath: String, isDirectory: Bool) throws {
            guard let key = identityKey(relativePath) else { return }

            if isDirectory {
                guard !files.contains(key) else { throw ValidationError.pathTypeConflict(relativePath) }
                directories.insert(key)
            } else {
                guard !directories.contains(key) else { throw ValidationError.pathTypeConflict(relativePath) }
                files.insert(key)
            }

            // Every ancestor is a directory, whichever kind this entry is.
            var parent = Self.parent(of: key)
            while let current = parent {
                guard !files.contains(current) else { throw ValidationError.pathTypeConflict(relativePath) }
                directories.insert(current)
                parent = Self.parent(of: current)
            }
        }

        /// The enclosing directory of a normalized path, or nil at the top.
        private static func parent(of path: String) -> String? {
            guard let separator = path.lastIndex(of: "/") else { return nil }
            let parent = String(path[path.startIndex..<separator])
            return parent.isEmpty ? nil : parent
        }
    }

    /// Checks an entry against the paths already implied by earlier entries.
    static func validateImpliedDirectories(relativePath: String, isDirectory: Bool,
                                           in implied: inout ImpliedDirectories) throws {
        try implied.claim(relativePath, isDirectory: isDirectory)
    }

    /// The form two paths must share to be the same file on the destination volume.
    ///
    /// `nil` for a path that names nothing (empty, or a single separator).
    static func identityKey(_ relativePath: String) -> String? {
        let trimmed = relativePath.hasSuffix("/") ? String(relativePath.dropLast()) : relativePath
        let normalized = trimmed.precomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        return normalized.isEmpty ? nil : normalized
    }

    /// The components of an entry name with the `.` components removed.
    ///
    /// `./Payload/App.app/Info.plist`, `Payload/./App.app/Info.plist` and
    /// `Payload/App.app/Info.plist` all name one file, and the first is what several packers
    /// write. Removing the `.` components here keeps a validation this file performs and the
    /// path `IPAExtractor` writes describing the same file. `..` is left in place, so the
    /// checks that refuse it stay the ones that decide.
    static func normalizedComponents(_ path: String) -> [String] {
        path.utf8.split(whereSeparator: { $0 == 47 || $0 == 92 })
            .map { String(decoding: $0, as: UTF8.self) }
            .filter { $0 != "." }
    }

    /// Normalize the base before appending, so Foundation cannot resolve an
    /// alias such as /var -> /private/var on only one side of the comparison.
    /// Compare path components, not string prefixes ("work-other" is not "work").
    static func validateDestination(relativePath: String, root: URL) throws {
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let path = relativePath.replacingOccurrences(of: "\\", with: "/")
        let parts = normalizedComponents(path)
        guard path.utf8.first != 47, path.utf8.first != 126, !path.utf8.contains(0),
              !parts.isEmpty, !parts.contains(where: { $0 == ".." || $0.utf8.contains(58) }) else {
            throw ValidationError.traversalPath(relativePath)
        }

        // `resolvingSymlinksInPath()` cannot resolve an intermediate link when
        // the final component does not exist yet, which is exactly the archive
        // case (`escape/outside`). Walk the existing prefixes under the base and
        // reject any symlink: a write must never be redirected through one.
        var prefix = base
        for part in parts {
            prefix.appendPathComponent(String(part))
            let link = try? prefix.resourceValues(forKeys: [.isSymbolicLinkKey]) // try? ok: no prefix, no link
            if link?.isSymbolicLink == true {
                throw ValidationError.symbolicLink(relativePath)
            }
        }

        let destination = base.appendingPathComponent(relativePath).standardizedFileURL
        // URL.pathComponents can retain a terminal directory marker on Darwin.
        // Ignore separators consistently on BOTH sides (Payload/ is a directory,
        // not a traversal), while preserving strict component boundaries.
        let baseComponents = base.path.split(separator: "/", omittingEmptySubsequences: true)
        let destinationComponents = destination.path.split(separator: "/", omittingEmptySubsequences: true)
        guard destinationComponents.count > baseComponents.count,
              destinationComponents.starts(with: baseComponents) else {
            throw ValidationError.traversalPath(relativePath)
        }
    }

}
