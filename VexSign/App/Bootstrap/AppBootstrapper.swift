//  AppBootstrapper.swift
//  VexSign

import Foundation
import LocalAuthentication
import OSLog
import Security

actor AppBootstrapper {
    private let rootOverride: URL?
    private let probeKeychain: @Sendable () -> OSStatus
    private let logger = Logger(subsystem: "VexSign", category: "bootstrap")
    private var preparedDirectories = false

    init(root: URL? = nil, probeKeychain: @escaping @Sendable () -> OSStatus = AppBootstrapper.keychainStatus) {
        self.rootOverride = root
        self.probeKeychain = probeKeychain
    }

    /// Prepares the dedicated sandbox namespace and probes read access without fetching credentials.
    /// Directory work is performed once per process-owned instance; a later call can retry Keychain access.
    func prepare() throws {
        do {
            try Task.checkCancellation()
            if !preparedDirectories {
                try prepareDirectories()
                preparedDirectories = true
            }
            try Task.checkCancellation()
            let status = probeKeychain()
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw VexSignError.keychainAccessDenied
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logger.error("Startup preparation unavailable: ***REDACTED***")
            throw error
        }
    }

    private func prepareDirectories() throws {
        let files = FileManager.default
        let root = try rootOverride ?? files.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("CoreDomain", isDirectory: true)
        let workspaces = root.appendingPathComponent("SigningWorkspaces", isDirectory: true)
        try ensureDirectory(root, using: files)
        try ensureDirectory(root.appendingPathComponent("Packages", isDirectory: true), using: files)
        try ensureDirectory(workspaces, using: files)

        // Only UUID directories in this process-owned namespace are staging workspaces.
        // Existing engines and app extensions use separate roots and are not swept here.
        let children = try files.contentsOfDirectory(at: workspaces, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        for child in children {
            try Task.checkCancellation()
            guard UUID(uuidString: child.lastPathComponent) != nil else { continue }
            let properties = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if properties.isDirectory == true, properties.isSymbolicLink == false {
                try files.removeItem(at: child)
            }
        }
    }

    private func ensureDirectory(_ url: URL, using files: FileManager) throws {
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        let properties = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard properties.isDirectory == true, properties.isSymbolicLink == false else {
            throw VexSignError.store("The sandbox directory is unavailable.")
        }
    }

    private static func keychainStatus() -> OSStatus {
        let context = LAContext()
        context.interactionNotAllowed = true
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "VexSign.BootstrapProbe",
            kSecAttrAccount as String: "readiness",
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationContext as String: context
        ]
        return SecItemCopyMatching(query as CFDictionary, nil)
    }
}
