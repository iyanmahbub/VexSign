//  EncryptedBackupProviding.swift
//  VexSign

import Foundation

struct EncryptedBackupContents: Codable, Equatable, Sendable {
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

@MainActor
protocol EncryptedBackupProviding {
    func exportMetadata(passphrase: String) async throws -> URL
    func reviewMetadata(at url: URL, passphrase: String, confirmation: String) async throws -> EncryptedBackupContents
}
