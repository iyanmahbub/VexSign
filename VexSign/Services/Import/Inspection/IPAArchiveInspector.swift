//  IPAArchiveInspector.swift
//  VexSign

import Foundation
import ZIPFoundation

enum IPAArchiveInspector {
    static func summarize(
        _ source: URL,
        useUnicodePaths: Bool = true,
        checkpoint: () throws -> Void = { try Task.checkCancellation() }
    ) throws -> AppBundleInspection.ArchiveSummary {
        // No destination: the shared validator checks structure, paths, counts,
        // sizes and compression ratios but does not repeat a storage preflight.
        let validated = try ArchiveSafetyValidator.validate(source, useUnicodePaths: useUnicodePaths, checkpoint: checkpoint)
        return try summarize(validated, checkpoint: checkpoint)
    }

    static func summarize(_ validated: ArchiveSafetyValidator.ValidatedZIP, checkpoint: () throws -> Void) throws -> AppBundleInspection.ArchiveSummary {
        var entryCount = 0
        var total: UInt64 = 0
        var largestPath: String?
        var largestBytes: UInt64 = 0
        var methods: Set<String> = []
        var payloadDirectories = Set<String>()
        var hasPayload = false

        for (entry, path) in zip(validated.archive, validated.paths) {
            try checkpoint()
            entryCount += 1
            total += entry.uncompressedSize
            if entry.uncompressedSize > largestBytes {
                largestBytes = entry.uncompressedSize
                largestPath = path
            }
            // ZIPFoundation exposes only isCompressed on Entry; the codec name is not public.
            methods.insert(entry.isCompressed ? "compressed" : "stored")
            let components = ArchiveSafetyValidator.normalizedComponents(path)
            if components.first == "Payload", components.count > 1 || entry.type == .directory {
                hasPayload = true
                if components.count >= 2, components[1].lowercased().hasSuffix(".app"),
                   components.count > 2 || entry.type == .directory {
                    payloadDirectories.insert(components[1])
                }
            }
        }
        guard entryCount == validated.paths.count else { throw ArchiveSafetyValidator.ValidationError.unreadable }
        return .init(entryCount: entryCount,
                     totalExpandedBytes: total,
                     largestEntryPath: largestPath,
                     largestEntryBytes: largestBytes,
                     compressionMethods: methods.sorted(),
                     hasPayloadDirectory: hasPayload,
                     payloadAppBundleCount: payloadDirectories.count)
    }
}
