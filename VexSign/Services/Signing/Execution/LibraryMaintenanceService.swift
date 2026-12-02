//  LibraryMaintenanceService.swift
//  VexSign

import Foundation
import IDeviceSwift
import os

@MainActor
final class LibraryMaintenanceService: LibraryMaintenanceProviding {
    private let repository: CoreDataWorkspaceRepository
    private let installation: any LibraryInstallationProviding
    private let originals: OriginalIPAStore
    private let work = LibraryMaintenanceWork()
    private var active: Set<String> = []
    private var storage: Storage { repository.storage }

    init(repository: CoreDataWorkspaceRepository, installation: any LibraryInstallationProviding,
         originals: OriginalIPAStore = .shared) {
        self.repository = repository
        self.installation = installation
        self.originals = originals
    }

    func priorIdentity(_ reference: LibraryAppReference) -> PriorSigningIdentity {
        guard let app = try? storage.managedApp(matching: reference) else { return .none } // try? ok: missing library row cannot be used as prior evidence
        return SigningContinuity.previousIdentity(for: app, storage: storage)
    }

    func hasOriginal(_ reference: LibraryAppReference) -> Bool {
        guard OriginalIPAPreferences.stored().enabled, let app = try? storage.managedApp(matching: reference), // try? ok: advisory availability; refresh checks the file again
              let directory = storage.getUuidDirectory(for: app) else { return false }
        return originals.contains(in: directory)
    }

    func enforceOriginalsLimit() async {
        await work.enforceLimit(originals)
    }

    func refresh(_ reference: LibraryAppReference) async throws -> RefreshInstallReceipt {
        let target: RefreshInstallTarget
        if try requireNativeRoute(reference) == .server { target = .localOTA }
        else { target = try await reviewedPairingTarget(device: nil) }
        let result = try await signRefresh(reference, requireOriginal: true, accountRequest: nil, handoff: nil)
        try Task.checkCancellation()
        try requireAccess(reference)
        let artifact = try LibraryAppReference(app: result.output)
        return try await installation.enqueueRefresh(artifact, constraint: result.baseline.installationConstraint(target: target, bundleFingerprint: result.bundleFingerprint))
    }

    func accountRefreshRequest(_ reference: LibraryAppReference, device: String, team: String,
                               requireOriginal: Bool) async throws -> AccountRefreshRequest {
        if requireOriginal, !hasOriginal(reference) { throw LibraryMaintenanceError.originalUnavailable }
        guard try requireNativeRoute(reference) == .idevice else { throw LibraryMaintenanceError.installRoute }
        let target = try await reviewedPairingTarget(device: device)
        guard let app = try storage.managedApp(matching: reference) as? Signed, let certificate = app.certificate,
              let uuid = certificate.uuid, !certificate.revoked, let bundle = storage.getAppDirectory(for: app) else {
            throw LibraryMaintenanceError.identityUnavailable
        }
        let lease = try AppOperationRegistry.shared.acquire(AppOperationRegistry.key(reference))
        defer { withExtendedLifetime(lease) {} }
        let baseline = try await work.baseline(bundle)
        guard !certificate.revoked, let leaf = certificate.appliedCertificateDER, baseline.fingerprint == ParsedSigningIdentity.fingerprint(of: leaf),
              baseline.teamIdentifier == team, baseline.isDevelopment,
              baseline.provisionedDevices.contains(where: { $0.caseInsensitiveCompare(device) == .orderedSame }),
              app.identifier == baseline.bundleIdentifier else { throw LibraryMaintenanceError.sourceMismatch }
        return .init(correlationID: UUID(), app: reference, deviceIdentifier: device, bundleIdentifier: baseline.bundleIdentifier,
            teamIdentifier: team, certificateUUID: uuid, profileUUID: baseline.profileUUID, baselineExpiry: baseline.expiry,
            certificateFingerprint: baseline.fingerprint, baselineProfileDigest: baseline.digest, installTarget: target)
    }

    func signAccountRefresh(_ request: AccountRefreshRequest, handoff: AccountRefreshHandoff,
                            requireOriginal: Bool) async throws -> AccountRefreshSignedArtifact {
        let result = try await signRefresh(request.app, requireOriginal: requireOriginal, accountRequest: request, handoff: handoff)
        guard let uuid = result.output.uuid, let certificate = result.output.certificate?.uuid else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        return .init(artifactID: uuid, certificateUUID: certificate, bundleIdentifier: result.baseline.bundleIdentifier,
            profileUUID: result.baseline.profileUUID, expiresAt: result.baseline.expiry,
            constraint: result.baseline.installationConstraint(target: request.installTarget, bundleFingerprint: result.bundleFingerprint))
    }

    func submitAccountRefresh(_ artifact: AccountRefreshSignedArtifact, request: AccountRefreshRequest) async throws -> RefreshInstallReceipt {
        try requireAccess(request.app)
        guard artifact.constraint.target == request.installTarget else { throw LibraryMaintenanceError.sourceMismatch }
        let reference = LibraryAppReference(recordID: nil, uuid: artifact.artifactID, isSigned: true)
        return try await installation.enqueueRefresh(reference, constraint: artifact.constraint)
    }

    private func reviewedPairingTarget(device: String?) async throws -> RefreshInstallTarget {
        let request = try await PairingBridge.installationRequest()
        try Task.checkCancellation()
        guard let target = RefreshInstallTarget.paired(request),
              device.map({ request.expectedDeviceIdentifier == PairingRecordDocument.normalizeDeviceIdentifier($0) }) ?? true else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        return target
    }

    @discardableResult
    private func requireNativeRoute(_ reference: LibraryAppReference) throws -> InstallMethodKind {
        try requireAccess(reference)
        let report = try installation.readiness(app: reference)
        guard report.method == .server || report.method == .idevice else { throw LibraryMaintenanceError.installRoute }
        switch report.readiness {
        case .ready, .unknown: return report.method // Trust and target are checked by the installer.
        case .missing(let reason), .unavailable(let reason): throw LibraryMaintenanceError.installReadiness(reason)
        }
    }

    private func signRefresh(_ reference: LibraryAppReference, requireOriginal: Bool, accountRequest: AccountRefreshRequest?,
                             handoff: AccountRefreshHandoff?) async throws -> (output: Signed, baseline: LibrarySigningBaseline, bundleFingerprint: String) {
        let key = AppOperationRegistry.key(reference)
        guard active.insert(key).inserted else { throw AppOperationRegistry.Busy() }
        defer { active.remove(key) }
        try requireNativeRoute(reference)
        guard let app = try storage.managedApp(matching: reference) as? Signed,
              let certificate = app.certificate, !certificate.revoked,
              let identifier = app.identifier, let bundle = storage.getAppDirectory(for: app),
              let directory = storage.getUuidDirectory(for: app) else { throw LibraryMaintenanceError.identityUnavailable }
        // The reviewed source is fixed: eviction must not silently substitute
        // a different bundle (or a new cache entry) during an account flow.
        let usingOriginal = requireOriginal
        let lease = try AppOperationRegistry.shared.acquire(key)
        defer { lease.release() }
        let device = accountRequest?.deviceIdentifier ?? PairingBridge.inspectPairingRecord().udid
        let baseline = try await work.baseline(bundle)
        let identity = certificate.objectID.uriRepresentation().absoluteString
        guard baseline.bundleIdentifier == identifier else { throw LibraryMaintenanceError.sourceMismatch }
        if let accountRequest {
            guard accountRequest.bundleIdentifier == identifier, accountRequest.baselineExpiry == baseline.expiry,
                  accountRequest.profileUUID == baseline.profileUUID, accountRequest.teamIdentifier == baseline.teamIdentifier,
                  accountRequest.certificateFingerprint == baseline.fingerprint, accountRequest.baselineProfileDigest == baseline.digest,
                  certificate.uuid?.caseInsensitiveCompare(accountRequest.certificateUUID) == .orderedSame,
                  try await reviewedPairingTarget(device: accountRequest.deviceIdentifier) == accountRequest.installTarget else {
                throw LibraryMaintenanceError.sourceMismatch
            }
        }
        let source = usingOriginal ? try await importOriginal(directory, origin: app.source) : app
        defer { if usingOriginal { discardScratch(source) } }
        try Task.checkCancellation()
        guard let sourceBundle = storage.getAppDirectory(for: source),
              source.identifier == (usingOriginal ? (app.originalIdentifier ?? identifier) : identifier),
              SignatureVerifier.readInfo(at: sourceBundle)?["CFBundleVersion"] as? String == baseline.build else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        let saved = SigningProfileStore.shared.profile(forBundleID: identifier)
            ?? SigningProfileStore.shared.profile(forBundleID: app.originalIdentifier)
        // A one-shot injection cannot be reconstructed from the original. Do
        // not silently install a non-equivalent replacement over the old app.
        if usingOriginal, saved?.oneShotFileNames.isEmpty == false { throw LibraryMaintenanceError.originalNeedsCustomization }
        var options = usingOriginal ? (saved?.options ?? .defaultOptions).resolved(for: source) : .defaultOptions
        options.appIdentifier = identifier
        options.appName = usingOriginal && app.name != source.name ? app.name : nil
        options.appVersion = usingOriginal && baseline.version != source.version ? baseline.version : nil
        options.signingOption = .default
        options.automaticallyResolveSigningIdentity = false
        options.componentSigningPreferences = nil
        options.removeProvisioning = false
        options.post_installAppAfterSigned = false
        options.autoRemoveUnsupportedExtensions = false
        options.removeAppExtensions = false
        let review = try await inspect(sourceBundle, options: options, preferred: identity,
            device: device, selection: .init(profileExpiryAfter: baseline.expiry, mainProfileUUID: handoff?.profileUUID,
                mainApplicationIdentifier: baseline.applicationIdentifier))
        guard review.isReady else { throw LibraryMaintenanceError.newerProfileRequired }
        guard review.components.first?.resolvedPreference?.certificateFingerprint == baseline.fingerprint else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        // Signing acquires its own exclusive lease. The authorization binds the
        // copy reviewed here to the one it stages and rechecks before signing.
        try requireAccess(reference)
        if !usingOriginal { lease.release() }
        let output = try await sign(source, options: options, review: review, notices: [], preservePriorSigner: !usingOriginal)
        let renewed: LibrarySigningBaseline
        let bundleFingerprint: String
        do {
            let oldLease = usingOriginal ? nil : try AppOperationRegistry.shared.acquire(key)
            let outputLease = try AppOperationRegistry.shared.acquire(AppOperationRegistry.key(output))
            defer { oldLease?.release(); outputLease.release() }
            try Task.checkCancellation()
            guard !certificate.revoked, output.certificate?.objectID == certificate.objectID,
                  try await work.baseline(bundle) == baseline, let signedBundle = storage.getAppDirectory(for: output) else {
                throw LibraryMaintenanceError.sourceMismatch
            }
            renewed = try await work.baseline(signedBundle)
            try baseline.requireRenewal(renewed, profileUUID: handoff?.profileUUID)
            if let handoff, renewed.expiry != handoff.expiresAt { throw LibraryMaintenanceError.sourceMismatch }
            try await work.requireRetainedComponents(old: bundle, new: signedBundle)
            bundleFingerprint = try await work.fingerprint(signedBundle)
            try Task.checkCancellation()
            if usingOriginal, let outputDirectory = storage.getUuidDirectory(for: output) {
                await work.inherit(originals, from: directory, to: outputDirectory)
            }
        } catch {
            discardScratch(output)
            throw error
        }
        settle(app, output)
        return (output, renewed, bundleFingerprint)
    }

    func selfHeal(_ reference: LibraryAppReference) async throws -> LibraryAppRecord {
        try requireAccess(reference)
        let key = AppOperationRegistry.key(reference)
        guard active.insert(key).inserted else { throw AppOperationRegistry.Busy() }
        defer { active.remove(key) }
        guard let app = try storage.managedApp(matching: reference) as? Signed, let cert = app.certificate,
              cert.revoked, let certUUID = cert.uuid,
              let verdict = CertificateRevocationSnapshot.stored(forCertificateUUID: certUUID), verdict.status == .revoked,
              let source = storage.getAppDirectory(for: app) else { throw LibraryMaintenanceError.noReplacement }
        let lease = try AppOperationRegistry.shared.acquire(key)
        defer { lease.release() }
        guard let previous = try await work.signer(source), verdict.matchesSigner(previous),
              let leaf = cert.appliedCertificateDER, previous == ParsedSigningIdentity.fingerprint(of: leaf) else {
            throw LibraryMaintenanceError.sourceMismatch
        }
        let health: [String: CertificateRevocationSnapshot] = Dictionary(uniqueKeysWithValues: storage.getAllCertificates().compactMap { certificate in
            guard let uuid = certificate.uuid, let status = CertificateRevocationSnapshot.stored(forCertificateUUID: uuid) else { return nil }
            return (certificate.objectID.uriRepresentation().absoluteString, status)
        })
        let options = Options.defaultOptions
        let review = try await inspect(source, options: options, preferred: nil,
            device: PairingBridge.inspectPairingRecord().udid, selection: .init(selfHealStatus: health, excludingFingerprint: previous))
        guard review.isReady else { throw LibraryMaintenanceError.noReplacement }
        try requireAccess(reference)
        lease.release() // The coordinator takes its own lease and revalidates the exact reviewed tree.
        let output = try await sign(app, options: options, review: review,
            notices: ["Certificate Self-Heal selected a compatible replacement. The repaired copy is not installed automatically."],
            preservePriorSigner: false)
        settle(app, output)
        return try repository.appRecord(output)
    }

    private func requireAccess(_ reference: LibraryAppReference) throws {
        let locks = AppLockManager.shared
        guard !locks.isLocked, !locks.isStrictlyHidden(reference.uuid),
              !locks.isAppLocked(reference.uuid) || locks.isSessionUnlocked(reference.uuid) else {
            throw LibraryMaintenanceError.locked
        }
    }

    private func discardScratch(_ app: AppInfoPresentable) {
        if !storage.deleteApp(for: app) {
            FileLogger.warn("Maintenance could not discard a scratch library copy.", category: "signing")
        }
    }

    private func settle(_ source: AppInfoPresentable, _ output: Signed) {
        CleanupManager.shared.finishSign(source: source, output: output, origin: .maintenance, sweepsStorage: false)
    }

    private func importOriginal(_ directory: URL, origin: URL?) async throws -> AppInfoPresentable {
        let workspace = try InstallationArchive()
        defer { withExtendedLifetime(workspace) {} }
        let archive = workspace.directory.appendingPathComponent("Original.ipa")
        try await work.stage(originals, from: directory, to: archive)
        try Task.checkCancellation()
        // If cancellation races a committed import, the caller acquires the
        // row first, then its defer removes that scratch copy.
        let reference = try await PackageImportService.importReference(archive, originURL: origin, retainOriginal: false)
        return try storage.managedApp(matching: reference)
    }

    private func inspect(_ bundle: URL, options: Options, preferred: String?,
                         device: String?, selection: SigningResolutionSession.Selection) async throws -> SigningResolutionReview {
        let inventory = try SigningIdentityStore.snapshot(storage: storage)
        return try await work.review(bundle: bundle, options: options, inventory: inventory, preferred: preferred,
                                     device: device, selection: selection)
    }

    private func sign(_ app: AppInfoPresentable, options: Options, review: SigningResolutionReview,
                      notices: [String], preservePriorSigner: Bool) async throws -> Signed {
        try Task.checkCancellation()
        guard let authorization = review.authorization, let identity = review.mainIdentityReference,
              review.plannedRemovals.isEmpty else { throw SigningResolutionSession.refusal(review) }
        let certificate = try storage.managedCertificate(id: identity)
        var pinned = options
        pinned.componentSigningPreferences = Dictionary(uniqueKeysWithValues: review.components.compactMap { component in
            component.resolvedPreference.map { (component.id, $0) }
        })
        let id = UUID().uuidString
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let result: Result<Signed, Error> = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                PackageSigningCoordinator.signPackage(app, using: pinned, icon: nil, certificate: certificate,
                    notices: notices, requestID: id, reviewedAuthorization: authorization,
                    preservePriorSigner: preservePriorSigner,
                    isCancellationRequested: { cancelled.withLock { $0 } }) { result in continuation.resume(returning: result) }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
            Task { @MainActor in SigningService.shared.cancel(id) }
        }
        return try result.get()
    }

}

/// Only value snapshots cross the worker boundary. Structured calls inherit
/// cancellation, without retaining a Core Data row on the file-system worker.
actor LibraryMaintenanceWork {
    func enforceLimit(_ originals: OriginalIPAStore) { originals.enforceLimit() }

    func inherit(_ originals: OriginalIPAStore, from source: URL, to directory: URL) {
        originals.inherit(from: source, to: directory)
    }

    func stage(_ originals: OriginalIPAStore, from directory: URL, to archive: URL) throws {
        try Task.checkCancellation()
        try originals.stage(from: directory, to: archive)
    }

    func fingerprint(_ bundle: URL) throws -> String {
        try SigningResolutionSession.sourceFingerprint(in: bundle)
    }

    func baseline(_ bundle: URL) throws -> LibrarySigningBaseline {
        try Task.checkCancellation()
        return try LibrarySigningBaseline.read(bundle)
    }

    func requireRetainedComponents(old: URL, new: URL) throws {
        let before = SigningPlan.make(appBundle: old).profileBoundComponents
        let after = SigningPlan.make(appBundle: new).profileBoundComponents
        guard before.map(\.path).sorted() == after.map(\.path).sorted() else { throw LibraryMaintenanceError.sourceMismatch }
        for path in ["."] + before.map(\.path) {
            try Task.checkCancellation()
            let a = path == "." ? old : old.appendingPathComponent(path)
            let b = path == "." ? new : new.appendingPathComponent(path)
            guard let oldExe = SigningInputValidation.executable(in: a), let newExe = SigningInputValidation.executable(in: b),
                  let left = MachOEntitlements.read(forExecutableAt: oldExe), let right = MachOEntitlements.read(forExecutableAt: newExe),
                  MachOEntitlements.equivalent(left, right),
                  try SignatureVerifier.authenticatedSigner(at: oldExe).fingerprint == SignatureVerifier.authenticatedSigner(at: newExe).fingerprint else {
                throw LibraryMaintenanceError.sourceMismatch
            }
        }
    }

    func signer(_ bundle: URL) throws -> String? {
        try Task.checkCancellation()
        guard let executable = SigningInputValidation.executable(in: bundle) else { return nil }
        return try SignatureVerifier.authenticatedSigner(at: executable).fingerprint
    }

    func review(bundle: URL, options: Options, inventory: [SigningIdentityStore.Input], preferred: String?,
                device: String?, selection: SigningResolutionSession.Selection) throws -> SigningResolutionReview {
        try SigningResolutionSession.review(bundle: bundle, options: options, inventory: inventory,
            preferredIdentity: preferred, deviceUDID: device, selection: selection)
    }
}
