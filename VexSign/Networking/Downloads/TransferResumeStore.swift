//  TransferResumeStore.swift
//  VexSign

import CryptoKit
import Foundation

actor TransferResumeStore {
    struct Record: Codable, Hashable, Sendable {
        let source: URL
        let digest: String
        let wifiOnly: Bool
        let resumeData: Data?
    }

    static let maximumResumeBytes = 512 * 1024
    private let root: URL

    init(root: URL = URL.applicationSupportDirectory.appendingPathComponent("Transfers", isDirectory: true)) {
        self.root = root
    }

    func load(_ request: Record) throws -> Record? {
        let url = path(request)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false,
              let size = info.fileSize, size <= 768 * 1024 else { return nil }
        let record = try JSONDecoder().decode(Record.self, from: Data(contentsOf: url))
        guard record.source == request.source, record.digest == request.digest, record.wifiOnly == request.wifiOnly,
              (record.resumeData?.count ?? 0) <= Self.maximumResumeBytes else { return nil }
        return record
    }

    func entries() throws -> [RestoredTransfer] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: root.path) else { return [] }
        guard let files = manager.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
                                             options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]) else { return [] }
        var entries: [RestoredTransfer] = []
        for case let url as URL in files.prefix(128) {
            try Task.checkCancellation()
            guard url.pathExtension == "json",
                  let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]), // try? ok: skip unreadable entries
                  info.isRegularFile == true, info.isSymbolicLink == false, let size = info.fileSize, size <= 768 * 1024,
                  let data = try? Data(contentsOf: url), // try? ok: a concurrently removed entry is absent
                  let record = try? JSONDecoder().decode(Record.self, from: data), // try? ok: discard malformed recovery files
                  path(record) == url, (record.resumeData?.count ?? 0) <= Self.maximumResumeBytes else { continue }
            entries.append(.init(source: record.source, digest: record.digest, wifiOnly: record.wifiOnly,
                                 state: record.resumeData?.isEmpty == false ? .resumeAvailable : .restartRequired))
        }
        return entries
    }

    func save(_ record: Record) throws {
        guard record.source.absoluteString.utf8.count <= 4096,
              (record.resumeData?.count ?? 0) <= Self.maximumResumeBytes else { throw VexSignError.archiveSizeLimitExceeded }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: path(record), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func remove(_ record: Record) throws {
        let url = path(record)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    private func path(_ record: Record) -> URL {
        let key = Data("\(record.digest):\(record.wifiOnly):\(record.source.absoluteString)".utf8)
        let name = SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
        return root.appendingPathComponent(name).appendingPathExtension("json")
    }
}
