//  VaultLiveContainerExport.swift
//  VexSign

import Foundation
import Security
import SideSign

/// Produces the two files needed to configure the host. The selected original CMS
/// is read afresh; a Vault metadata row is not a provisioning profile that can be exported.
enum VaultLiveContainerExport {
    enum Failure: LocalizedError {
        case password, profile, key

        var errorDescription: String? {
            switch self {
            case .password: "Set a password of at least eight characters for the exported certificate."
            case .profile: "Choose a current iOS provisioning profile for the LiveContainer host that authorizes this certificate."
            case .key: "The selected private key is unavailable or cannot be exported as a password-protected certificate."
            }
        }
    }

    static func prepare(identity: SecIdentity, certificate: VaultCertificate, profileData: Data,
                        password: String) throws -> VaultLiveContainerExportFile {
        guard (8...128).contains(password.utf8.count), !password.contains("\0") else { throw Failure.password }
        let now = Date()
        let profile = try ProvisioningProfileParser.parse(profileData, now: now)
        guard profile.Platform.contains("iOS"), profile.profileType != .distribution,
              let issued = certificate.notBefore, let expires = certificate.notAfter, issued <= now, now < expires,
              let team = certificate.teamIdentifier, profile.TeamIdentifier.contains(team),
              profile.DeveloperCertificates?.map(ParsedSigningIdentity.fingerprint(of:)).contains(certificate.fingerprint) == true else {
            throw Failure.profile
        }
        var leaf: SecCertificate?
        var key: SecKey?
        guard SecIdentityCopyCertificate(identity, &leaf) == errSecSuccess, let leaf,
              SecIdentityCopyPrivateKey(identity, &key) == errSecSuccess, let key,
              let keyData = SecKeyCopyExternalRepresentation(key, nil) as Data? else { throw Failure.key }
        let certificateData = SecCertificateCopyData(leaf) as Data
        guard ParsedSigningIdentity.fingerprint(of: certificateData) == certificate.fingerprint else { throw Failure.key }
        let p12: Data
        do { p12 = try PKCS12Parser.create(cert: certificateData, key: keyData, password: password) }
        catch { throw Failure.key }
        return try VaultLiveContainerExportFile(p12: p12, profile: profileData)
    }
}

/// The share completion owns this file. No password or unencrypted key is written to disk.
final class VaultLiveContainerExportFile: Sendable {
    let url: URL
    private let workspace: InstallationArchive

    init(p12: Data, profile: Data) throws {
        let workspace = try InstallationArchive()
        self.workspace = workspace
        let inputs = workspace.directory.appendingPathComponent("Files", isDirectory: true)
        let manager = FileManager.default
        try manager.createDirectory(at: inputs, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
        try p12.write(to: inputs.appendingPathComponent("LiveContainer.p12"), options: [.atomic, .completeFileProtection])
        try profile.write(to: inputs.appendingPathComponent("LiveContainer.mobileprovision"), options: [.atomic, .completeFileProtection])
        url = workspace.directory.appendingPathComponent("LiveContainer Signing Files.zip")
        try ArchiveEngine.zipDirectory(inputs, to: url, shouldKeepParent: false)
        try manager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        try manager.removeItem(at: inputs)
    }
}
