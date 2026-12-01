//  EncryptedBackupWorkspaceAdapter.swift
//  VexSign

import Foundation

@MainActor
struct EncryptedBackupWorkspaceAdapter: EncryptedBackupProviding {
    let service: EncryptedBackupService
    let profiles: () -> [NamedSigningProfile]
    let snapshot: () -> WorkspaceSnapshot

    func exportMetadata(passphrase: String) async throws -> URL {
        let workspace = snapshot()
        let apps: [EncryptedBackupContents.AppMetadata] = workspace.apps.compactMap { app in
            guard let id = app.identifier, let name = app.name, let version = app.version else { return nil }
            return .init(bundleIdentifier: id, displayName: name, version: version, buildNumber: "Unknown")
        }
        let presets = profiles().map { profile in
            SigningConfiguration(id: UUID(uuidString: profile.id) ?? UUID(), customBundleIdentifier: nil,
                                 customDisplayName: nil, stripAppExtensions: profile.options.removeAppExtensions,
                                 stripWatchApplication: false, stripUnsupportedAppGroups: false,
                                 enableFileSharing: profile.options.fileSharing,
                                 enablePPQProtection: profile.options.ppqProtection != .disabled,
                                 minimumOSVersionOverride: nil, injectedTweaks: [])
        }
        let contents = EncryptedBackupContents(repositorySources: workspace.repositories.compactMap(\.sourceURL), signingPresets: presets, apps: apps)
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("vexbackup")
        try await service.export(contents, to: url, passphrase: passphrase)
        return url
    }

    func reviewMetadata(at url: URL, passphrase: String, confirmation: String) async throws -> EncryptedBackupContents {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        return try await service.reviewRestore(from: url, passphrase: passphrase, confirmation: confirmation)
    }
}
