//  LibrarySigningBaseline.swift
//  VexSign

import Foundation

struct LibrarySigningBaseline: Equatable, Sendable {
    let fingerprint: String
    let profileUUID: UUID
    let expiry: Date
    let certificateExpiry: Date
    let digest: String
    let teamIdentifier: String
    let applicationIdentifier: String
    let keychainGroups: [String]
    let bundleIdentifier: String
    let version: String
    let build: String
    let provisionedDevices: [String]
    let isDevelopment: Bool

    /// The row may have been linked to a newer profile since this copy was
    /// signed. Only its embedded, authenticated profile supplies the baseline.
    static func read(_ bundle: URL, now: Date = Date()) throws -> Self {
        let bytes = try CertificateInputReader.read(bundle.appendingPathComponent("embedded.mobileprovision"))
        let profile = try ProvisioningProfileParser.parse(bytes, now: now, allowingExpiredForDisplay: true)
        guard profile.CreationDate <= now, let profileUUID = UUID(uuidString: profile.UUID),
              let executable = SigningInputValidation.executable(in: bundle) else { throw LibraryMaintenanceError.sourceMismatch }
        let signer = try SignatureVerifier.authenticatedSigner(at: executable)
        guard
              let certificateExpiry = signer.notAfter,
              CertificateManagementService.profileAuthorizes(signer, profile: profile),
              let info = SignatureVerifier.readInfo(at: bundle),
              let identifier = info["CFBundleIdentifier"] as? String, !identifier.isEmpty,
              let version = info["CFBundleShortVersionString"] as? String, !version.isEmpty,
              let build = info["CFBundleVersion"] as? String, !build.isEmpty,
              let entitlements = MachOEntitlements.read(forExecutableAt: executable),
              let appID = entitlements["application-identifier"] as? String,
              let profileAppID = profile.Entitlements?["application-identifier"]?.value as? String,
              let team = profile.TeamIdentifier.first,
              entitlements["com.apple.developer.team-identifier"] as? String == team,
              case .success(let appIDGrant) = ProfileApplicationIdentifierMatcher.parse(profileAppID),
              appID == appIDGrant.prefix + "." + identifier,
              ProfileApplicationIdentifierMatcher.match(applicationIdentifier: profileAppID, bundleIdentifier: identifier).outcome.isAuthorized,
              entitlements["keychain-access-groups"] == nil || entitlements["keychain-access-groups"] is [String] else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        return Self(fingerprint: signer.fingerprint, profileUUID: profileUUID, expiry: profile.ExpirationDate,
            certificateExpiry: certificateExpiry,
            digest: ParsedSigningIdentity.fingerprint(of: bytes), teamIdentifier: team,
            applicationIdentifier: appID, keychainGroups: (entitlements["keychain-access-groups"] as? [String] ?? []).sorted(),
            bundleIdentifier: identifier, version: version, build: build, provisionedDevices: profile.ProvisionedDevices ?? [],
            isDevelopment: profile.Entitlements?["get-task-allow"]?.value as? Bool == true)
    }

    func requireRenewal(_ output: Self, profileUUID expectedProfile: UUID?) throws {
        guard output.fingerprint == fingerprint, output.teamIdentifier == teamIdentifier,
              output.applicationIdentifier == applicationIdentifier, output.keychainGroups == keychainGroups,
              output.bundleIdentifier == bundleIdentifier, output.version == version, output.build == build,
              expectedProfile == nil || output.profileUUID == expectedProfile else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        guard min(output.expiry, output.certificateExpiry) > min(expiry, certificateExpiry), output.expiry > expiry else { throw LibraryMaintenanceError.newerProfileRequired }
    }
    func installationConstraint(target: RefreshInstallTarget, bundleFingerprint: String) -> RefreshInstallConstraint {
        .init(target: target, profileDigest: digest, bundleFingerprint: bundleFingerprint, certificateFingerprint: fingerprint,
              bundleIdentifier: bundleIdentifier, version: version, build: build)
    }

    func requireStagedCopy(_ constraint: RefreshInstallConstraint, bundleFingerprint: String, now: Date = Date()) throws {
        guard installationConstraint(target: constraint.target, bundleFingerprint: bundleFingerprint) == constraint,
              min(expiry, certificateExpiry) > now else { throw LibraryMaintenanceError.sourceMismatch }
    }
}
