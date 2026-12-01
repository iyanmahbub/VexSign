//  APFSWorkspaceStorage.swift
//  VexSign

import CryptoKit
import Darwin
import Foundation

struct APFSWorkspaceStorage: Sendable {
    struct StagedPackage: Sendable {
        let payload: URL
        let app: URL
    }

    func stage(_ package: AppPackage, in root: URL) throws -> StagedPackage {
        let files = FileManager.default
        let source = package.archiveURL
        guard source.isFileURL else { throw VexSignError.corruptedArchive }
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false, let size = values.fileSize else {
            throw VexSignError.corruptedArchive
        }
        guard Int64(size) <= TransferAcceptancePolicy.maximumPackageBytes else {
            throw VexSignError.archiveSizeLimitExceeded
        }
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        let copy = root.appendingPathComponent("input.ipa")
        if clonefile(source.path, copy.path, 0) != 0 {
            let failure = errno
            guard failure == EXDEV else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(failure))
            }
            try copyAcrossVolumes(source, to: copy, maximumSize: size)
        }
        let checksum = try measure(copy)
        guard checksum.size == package.fileSizeBytes, checksum.digest == package.sha256.lowercased() else {
            throw VexSignError.checksumVerificationFailed
        }
        let expanded = root.appendingPathComponent("expanded", isDirectory: true)
        try IPAExtractor.extract(copy, to: expanded)
        let payload = expanded.appendingPathComponent("Payload", isDirectory: true)
        let apps = try files.contentsOfDirectory(at: payload, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard apps.count == 1, let app = apps.first, app.pathExtension == "app" else {
            throw VexSignError.corruptedArchive
        }
        let properties = try app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard properties.isDirectory == true, properties.isSymbolicLink == false else {
            throw VexSignError.corruptedArchive
        }
        let info = try SigningBundlePolicy.readInfo(in: app)
        guard info["CFBundleIdentifier"] as? String == package.bundleIdentifier,
              info["CFBundleVersion"] as? String == package.buildNumber,
              info["CFBundleShortVersionString"] as? String == package.version else {
            throw VexSignError.corruptedArchive
        }
        return StagedPackage(payload: payload, app: app)
    }

    func publish(
        _ staged: StagedPackage, source: AppPackage, identifier: String,
        displayName: String, minimumOSVersion: String?, expiration: Date?, signedEntitlements: [String: EntitlementValue]? = nil
    ) throws -> AppPackage {
        let files = FileManager.default
        let support = try files.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let id = UUID()
        let destination = support.appendingPathComponent("CoreDomain/Packages", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        try files.createDirectory(at: destination, withIntermediateDirectories: true)
        let isSigned = signedEntitlements != nil
        let suffix = isSigned ? "signed" : "modified"
        guard let executable = SigningInputValidation.executable(in: staged.app) else { throw VexSignError.invalidMachOHeader }
        let architectures = MachOInspector.inspect(fileAt: executable).architectures.map(\.description)
        let name = "\(safeComponent(displayName))-\(safeComponent(source.version))-\(suffix).ipa"
        let archive = destination.appendingPathComponent(name)
        var committed = false
        defer { if !committed { discard(destination) } }
        try Task.checkCancellation()
        try AppArchiver.zip(payload: staged.payload, to: archive, compression: .defaultCompression)
        let checksum = try measure(archive)
        try Task.checkCancellation()
        committed = true
        return AppPackage(
            id: id, bundleIdentifier: identifier, displayName: displayName, version: source.version,
            buildNumber: source.buildNumber, minimumOSVersion: minimumOSVersion, architectures: architectures,
            entitlements: signedEntitlements ?? source.entitlements, fileSizeBytes: checksum.size, sha256: checksum.digest,
            archiveURL: archive, expirationDate: expiration, lifecycleState: isSigned ? .signed : .imported
        )
    }

    func discard(_ root: URL) {
        do { try FileManager.default.removeItem(at: root) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { return }
        catch { SigningLog.shared.warn("Could not discard signing work: ***REDACTED***") }
    }

    private func copyAcrossVolumes(_ source: URL, to destination: URL, maximumSize: Int) throws {
        guard FileManager.default.createFile(atPath: destination.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() } // try? ok: writes and synchronization already report errors
        _ = try stream(source, limit: UInt64(maximumSize)) { try output.write(contentsOf: $0) }
        try output.synchronize()
    }

    private func measure(_ file: URL) throws -> (size: UInt64, digest: String) {
        var digest = SHA256()
        let size = try stream(file, limit: UInt64(TransferAcceptancePolicy.maximumPackageBytes)) {
            digest.update(data: $0)
        }
        return (size, digest.finalize().map { String(format: "%02x", $0) }.joined())
    }

    private func stream(_ file: URL, limit: UInt64, consume: (Data) throws -> Void) throws -> UInt64 {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() } // try? ok: closing a read-only handle cannot change the result
        var total: UInt64 = 0
        while true {
            try Task.checkCancellation()
            guard let block = try input.read(upToCount: 256 * 1024), !block.isEmpty else { return total }
            guard UInt64(block.count) <= limit - total else { throw VexSignError.archiveSizeLimitExceeded }
            total += UInt64(block.count)
            try consume(block)
        }
    }

    private func safeComponent(_ name: String) -> String {
        let value = String(name.prefix(60).map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") ? $0 : "-" })
        return value.isEmpty ? "app" : value
    }
}
