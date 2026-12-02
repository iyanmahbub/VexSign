//  IPAExtractor.swift
//  VexSign

import Foundation
import ZIPFoundation

/// VexSign's import-only decoder. Runs on the import task, never a detached writer that
/// could keep touching the workspace after its owner starts cleanup. Uses the existing
/// ZIPFoundation dependency, not a forked decoder or a prebuilt third-party signer.
enum IPAExtractor {
    enum ExtractionError: LocalizedError {
        case checksum(String)
        case size(String)
        case duplicate(String)
        case timedOut
        case insufficientSpace

        var errorDescription: String? {
            switch self {
            case .checksum(let path): return "Archive checksum mismatch: \(path)"
            case .size(let path): return "Archive entry has an invalid expanded size: \(path)"
            case .duplicate(let path): return "Archive contains a conflicting output path: \(path)"
            case .insufficientSpace: return "Not enough free storage for the expanded IPA. Free up space and try again."
            case .timedOut: return "IPA extraction exceeded its time limit. The archive may be too large or damaged."
            }
        }
    }

    @discardableResult
    static func extract(
        _ source: URL,
        to root: URL,
        timeout: TimeInterval = 300,
        checkpoint: () throws -> Void = { try Task.checkCancellation() },
        progress: (Double) -> Void = { _ in }
    ) throws -> AppBundleInspection.ArchiveSummary {
        var started = ProcessInfo.processInfo.systemUptime
        func check() throws {
            let beforeCheckpoint = ProcessInfo.processInfo.systemUptime
            try checkpoint()
            // Pausing at a checkpoint must not consume the extraction deadline.
            started += ProcessInfo.processInfo.systemUptime - beforeCheckpoint
            guard ProcessInfo.processInfo.systemUptime - started < timeout else {
                throw ExtractionError.timedOut
            }
        }
        try check()
        let validated = try ArchiveSafetyValidator.validate(source, destination: root, useUnicodePaths: true, checkpoint: check)
        let summary = try IPAArchiveInspector.summarize(validated, checkpoint: check)
        let archive = validated.archive
        let manager = FileManager.default
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        let total = validated.uncompressedBytes
        // Check expanded bytes, not a multiple of the compressed IPA size.
        // Highly compressible valid apps can be far larger than their download.
        if let available = manager.availableImportantCapacity(at: root),
           available < Int64(total) + 16 * 1024 * 1024 {
            throw ExtractionError.insufficientSpace
        }
        var completed: UInt64 = 0
        var seen = Set<String>()
        var directoryAttributes: [(URL, [FileAttributeKey: Any])] = []
        var lastProgress = 0.0
        progress(0)

        let entries = archive.makeIterator()
        for path in validated.paths {
            try check()
            guard let entry = entries.next() else { throw ArchiveSafetyValidator.ValidationError.unreadable }
            guard !path.isEmpty else { continue }
            // Repeat containment validation immediately before every write.
            try ArchiveSafetyValidator.validateDestination(relativePath: path, root: root)
            let destination = root.appendingPathComponent(path).standardizedFileURL
            guard seen.insert(destination.path).inserted else {
                throw ExtractionError.duplicate(path)
            }
            switch entry.type {
            case .directory:
                var isDirectory: ObjCBool = false
                if manager.fileExists(atPath: destination.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                    throw ExtractionError.duplicate(path)
                }
                try manager.createDirectory(at: destination, withIntermediateDirectories: true)
                // Apply read-only modes/dates only after children have been written.
                // Archive metadata is untrusted: keep rwx bits, drop setuid/setgid/sticky
                // and group/other write before applying it to a real file.
                directoryAttributes.append((destination, ArchiveFileAttributesPolicy.sanitized(
                    entry.fileAttributes, isDirectory: true
                )))
            case .file:
                guard !manager.fileExists(atPath: destination.path) else {
                    throw ExtractionError.duplicate(path)
                }
                try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard manager.createFile(atPath: destination.path, contents: nil) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let output = try FileHandle(forWritingTo: destination)
                do {
                    var written: UInt64 = 0
                    let checksum = try archive.extract(entry, bufferSize: 256 * 1024) { data in
                        try check()
                        guard UInt64(data.count) <= entry.uncompressedSize - written else {
                            throw ExtractionError.size(path)
                        }
                        try output.write(contentsOf: data)
                        written += UInt64(data.count)
                        let fraction = total == 0 ? 0 : Double(completed + written) / Double(total)
                        // Never announce completion before CRC and metadata checks finish.
                        if fraction - lastProgress >= 0.01, fraction < 1 {
                            lastProgress = fraction
                            progress(fraction)
                        }
                    }
                    guard written == entry.uncompressedSize else { throw ExtractionError.size(path) }
                    guard checksum == entry.checksum else { throw ExtractionError.checksum(path) }
                    try output.close()
                } catch {
                    try? output.close() // try? ok: preserve the original extraction failure
                    throw error
                }
                try manager.setAttributes(
                    ArchiveFileAttributesPolicy.sanitized(entry.fileAttributes, isDirectory: false),
                    ofItemAtPath: destination.path
                )
            case .symlink:
                throw ArchiveSafetyValidator.ValidationError.symbolicLink(path)
            }
            completed += entry.uncompressedSize
        }
        guard entries.next() == nil else { throw ArchiveSafetyValidator.ValidationError.unreadable }
        for (directory, attributes) in directoryAttributes.reversed() {
            try check()
            try manager.setAttributes(attributes, ofItemAtPath: directory.path)
        }
        try check()
        progress(1)
        return summary
    }
}
