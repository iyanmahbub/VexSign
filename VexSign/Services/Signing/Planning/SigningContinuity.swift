//  SigningContinuity.swift
//  VexSign

import Foundation

/// The actual signer registered with an earlier artifact outranks default UI
/// selection. This is local evidence, not proof of what is installed on a device.
@MainActor
enum SigningContinuity {
    static func previousIdentity(for app: AppInfoPresentable, installedUUID: String? = nil,
                                 storage: Storage = .shared) -> PriorSigningIdentity {
        if let row = app as? Signed {
            guard let id = row.certificate?.objectID.uriRepresentation().absoluteString else { return .missing }
            return .pinned(id)
        }
        guard let identifier = app.identifier, !identifier.isEmpty else { return .none }
        let signed = previousCopies(for: app, installedUUID: installedUUID, storage: storage)
        if !signed.isEmpty || installedUUID != nil {
            // A newer library copy (including a Self-Heal result) is not proof
            // that the same signer is installed. Don't guess between certificates.
            let known = Set(signed.map(\.certificateID))
            guard known.count == 1, let id = signed.first?.certificateID else { return .missing }
            return .pinned(id)
        }
        if let profile = SigningProfileStore.shared.profile(forBundleID: identifier), let captured = profile.certificateUUID {
            guard profile.certificateFingerprint != nil, let uuid = UUID(uuidString: captured), let id = try? SigningIdentityStore.certificateReference(for: uuid) else { // try? ok: unresolvable saved identity blocks an unattended fallback
                return .missing
            }
            return .pinned(id)
        }
        return .none
    }
    static func previousCopies(for app: AppInfoPresentable, installedUUID: String?, storage: Storage = .shared) -> [LibraryAppRecord] {
        guard let identifier = app.identifier, !identifier.isEmpty else { return [] }
        return storage.getSignedApps().filter { candidate in
            if app.isSigned { return app.uuid != nil && candidate.uuid == app.uuid }
            if let installedUUID {
                return candidate.uuid == installedUUID && (candidate.identifier == identifier || candidate.originalIdentifier == identifier)
            }
            return candidate.identifier == identifier
        }
    }

    /// Check the certificate in the actual prior executable, not a profile's
    /// certificate list or the mutable relationship on the library row.
    nonisolated static func requireSigner(_ fingerprint: String?, matching bundles: [URL], expected: Int,
                                          savedFingerprint: String? = nil) throws {
        guard bundles.count == expected, expected <= 64 else { throw LibraryMaintenanceError.identityUnavailable }
        if let savedFingerprint, savedFingerprint != fingerprint { throw LibraryMaintenanceError.identityUnavailable }
        for bundle in bundles {
            try Task.checkCancellation()
            guard let fingerprint, let executable = SigningInputValidation.executable(in: bundle),
                  try SignatureVerifier.authenticatedSigner(at: executable).fingerprint == fingerprint else {
                throw LibraryMaintenanceError.identityUnavailable
            }
        }
    }

}
