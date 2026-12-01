//  EncryptedBackupService.swift
//  VexSign

import Foundation

actor EncryptedBackupService {
    struct Contents: Codable, Equatable, Sendable {
        struct AppMetadata: Codable, Equatable, Sendable {
            let bundleIdentifier: String
            let displayName: String
            let version: String
            let buildNumber: String
        }

        let repositorySources: [URL]
        let signingPresets: [SigningConfiguration]
        let apps: [AppMetadata]
    }

    private static let prefix = Data("VEXBK2\n\u{01}".utf8)
    private static let maximumBytes = 8 * 1024 * 1024

    /// Exports only metadata. Local tweak paths and credentials are not portable backup inputs.
    func export(_ contents: Contents, to destination: URL, passphrase: String) throws {
        try check(passphrase)
        try validate(contents)
        guard destination.isFileURL, destination.pathExtension.lowercased() == "vexbackup" else {
            throw BackupCrypto.Failure.badFormat
        }
        let json = try JSONEncoder().encode(contents)
        guard json.count <= Self.maximumBytes - 128 else { throw BackupCrypto.Failure.streamTooLarge }
        let ciphertext = try BackupCrypto.seal(json, password: passphrase)
        try Task.checkCancellation()
        try ciphertext.write(to: destination, options: [.atomic, .completeFileProtection])
    }

    /// Returns an authenticated preview only; the caller still owns any restore mutation.
    func reviewRestore(from source: URL, passphrase: String, confirmation: String) throws -> Contents {
        try check(passphrase)
        guard passphrase.utf8.elementsEqual(confirmation.utf8) else {
            throw VexSignError.invalidInput("Confirm the backup passphrase before restoring.")
        }
        guard source.isFileURL else { throw BackupCrypto.Failure.badFormat }
        let values = try source.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false, let size = values.fileSize,
              size <= Self.maximumBytes else { throw BackupCrypto.Failure.badFormat }
        let file = try FileHandle(forReadingFrom: source)
        defer { try? file.close() } // try? ok: closing the read-only handle cannot change authentication
        let ciphertext = try file.read(upToCount: Self.maximumBytes + 1) ?? Data()
        guard ciphertext.count == size, ciphertext.starts(with: Self.prefix) else {
            throw BackupCrypto.Failure.badFormat
        }
        let json = try BackupCrypto.unseal(ciphertext, password: passphrase)
        let contents = try JSONDecoder().decode(Contents.self, from: json)
        try validate(contents)
        return contents
    }

    private func check(_ passphrase: String) throws {
        try Task.checkCancellation()
        let length = passphrase.trimmingCharacters(in: .whitespacesAndNewlines).count
        guard length >= BackupCrypto.minimumPasswordLength, passphrase.utf8.count <= 1_024 else {
            throw BackupCrypto.Failure.passwordTooShort
        }
    }

    private func validate(_ contents: Contents) throws {
        guard contents.repositorySources.count <= 1_024, contents.signingPresets.count <= 1_024,
              contents.apps.count <= 10_000 else { throw BackupCrypto.Failure.streamTooLarge }
        for source in contents.repositorySources {
            try SourceURLPolicy.validateRestorable(source)
            guard source.absoluteString.utf8.count <= 4_096, source.query == nil, source.fragment == nil else {
                throw BackupCrypto.Failure.badFormat
            }
        }
        for preset in contents.signingPresets {
            guard preset.injectedTweaks.isEmpty,
                  [preset.customBundleIdentifier, preset.customDisplayName, preset.minimumOSVersionOverride]
                    .compactMap({ $0 }).allSatisfy({ $0.utf8.count <= 512 }) else {
                throw BackupCrypto.Failure.badFormat
            }
        }
        for app in contents.apps {
            guard [app.bundleIdentifier, app.displayName, app.version, app.buildNumber]
                .allSatisfy({ !$0.isEmpty && $0.utf8.count <= 512 }) else { throw BackupCrypto.Failure.badFormat }
        }
    }
}
