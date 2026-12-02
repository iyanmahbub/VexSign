//  OriginalIPAStore.swift
//  VexSign

import Darwin
import Foundation
import OSLog

/// Exact import bytes, separate from the extracted bundle. A sidecar follows
/// library deletion/rollback without a second manifest or database migration.
/// All mutations and staged clones are serialized; eviction never unlinks a
/// package being read by the refresh importer.
final class OriginalIPAStore: Sendable {
    static let shared = OriginalIPAStore(roots: [FileManager.default.unsigned, FileManager.default.signed])
    private static let name = ".vexsign-original.ipa"
    private let roots: [URL]
    private let preferences: @Sendable () -> OriginalIPAPreferences
    private let lock = NSLock()

    struct Entry: Equatable, Sendable {
        let url: URL
        let bytes: Int64
        let lastUsed: Date
    }

    init(roots: [URL], preferences: @escaping @Sendable () -> OriginalIPAPreferences = { .stored() }) {
        self.roots = roots
        self.preferences = preferences
    }

    static func leastRecentlyUsed(_ entries: [Entry], within limit: Int64) -> [Entry] {
        // Keep the most recent prefix that still fits, dropping the oldest
        // first. An original larger than the entire cap is never retained.
        var remaining = max(0, limit)
        var exceedsLimit = false
        return Array(entries.sorted {
            if $0.lastUsed != $1.lastUsed { return $0.lastUsed > $1.lastUsed }
            return $0.url.path < $1.url.path
        }.filter { entry in
            if entry.bytes > limit { return true }
            guard !exceedsLimit, entry.bytes <= remaining else { exceedsLimit = true; return true }
            remaining -= entry.bytes
            return false
        }.reversed())
    }

    func contains(in directory: URL) -> Bool {
        lock.withLock { entry(in: directory) != nil }
    }

    /// The import owns this staged file; renaming is enough to keep the exact IPA.
    func retainImport(_ input: URL, in directory: URL) {
        mutate { preferences in
            guard let size = fileSize(input), size <= preferences.limit,
                  let target = sidecar(in: directory) else { return }
            try publish(target) { try FileManager.default.moveItem(at: input, to: target) }
        }
    }

    /// Clones share physical APFS blocks but count as two originals until the
    /// source row is cleaned up. Never hard-link to a user-visible mutable file.
    func inherit(from source: URL, to directory: URL) {
        mutate { preferences in
            guard let original = entry(in: source), original.bytes <= preferences.limit,
                  let target = sidecar(in: directory) else { return }
            try publish(target) { try clone(original.url, to: target) }
        }
    }

    func stage(from directory: URL, to destination: URL) throws {
        try lock.withLock {
            guard preferences().enabled, let original = entry(in: directory) else {
                throw LibraryMaintenanceError.originalUnavailable
            }
            try clone(original.url, to: destination)
            do { try markUsed(original.url) }
            catch { Logger.misc.warning("Could not update original IPA usage.") }
        }
    }

    /// Clearing the opt-in deletes just originals, not app bundles or exports.
    func enforceLimit() {
        lock.withLock {
            let preferences = preferences()
            prune(limit: preferences.enabled ? preferences.limit : 0)
        }
        LibrarySizeSnapshot.invalidate()
    }

    private func mutate(_ work: (OriginalIPAPreferences) throws -> Void) {
        lock.withLock {
            let preferences = preferences()
            guard preferences.enabled else { return }
            do { try work(preferences) }
            catch { Logger.misc.warning("Could not retain the original IPA.") }
            prune(limit: preferences.limit)
        }
        LibrarySizeSnapshot.invalidate()
    }

    private func prune(limit: Int64) {
        let manager = FileManager.default
        let entries = roots.flatMap { root -> [Entry] in
            guard cleanDirectory(root), let directories = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] } // try? ok: missing library root holds no originals
            return directories.compactMap { entry(in: $0) }
        }
        for entry in Self.leastRecentlyUsed(entries, within: limit) {
            do { try manager.removeItem(at: entry.url) }
            catch { Logger.misc.warning("Could not evict an original IPA.") }
        }
    }

    private func sidecar(in directory: URL) -> URL? {
        let path = directory.standardizedFileURL
        let parent = path.deletingLastPathComponent()
        guard UUID(uuidString: path.lastPathComponent) != nil,
              roots.contains(where: { $0.standardizedFileURL.path == parent.path }),
              cleanDirectory(parent), cleanDirectory(path) else { return nil }
        return path.appendingPathComponent(Self.name)
    }

    private func entry(in directory: URL) -> Entry? {
        guard let file = sidecar(in: directory), let bytes = fileSize(file) else { return nil }
        let used = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate // try? ok: unreadable metadata sorts last
        return .init(url: file, bytes: bytes, lastUsed: used ?? .distantPast)
    }

    private func cleanDirectory(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false } // try? ok: an inaccessible directory is not eligible for caching
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    private func fileSize(_ url: URL) -> Int64? {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]), // try? ok: only a readable regular file can count as a cached original
              values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize, size > 0 else { return nil }
        return Int64(size)
    }

    private func publish(_ target: URL, transfer: () throws -> Void) throws {
        try transfer()
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600, .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                  ofItemAtPath: target.path)
            try markUsed(target)
        } catch {
            try? FileManager.default.removeItem(at: target) // try? ok: temporary/cache sidecar rollback
            throw error
        }
    }

    private func clone(_ source: URL, to target: URL) throws {
        guard clonefile(source.path, target.path, 0) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private func markUsed(_ url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        var file = url
        try file.setResourceValues(URLResourceValues(excludingFromBackup: true))
    }
}

private extension URLResourceValues {
    init(excludingFromBackup: Bool) {
        self.init()
        isExcludedFromBackup = excludingFromBackup
    }
}
