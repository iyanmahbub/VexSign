//  ZsignCodeSigner.swift
//  VexSign

import CoreFoundation
import Foundation

actor ZsignCodeSigner: CodeSigningPort {
    private struct Work: Sendable {
        let staged: APFSWorkspaceStorage.StagedPackage
        let previousSigner: String?
    }

    private struct PatchedWork: Sendable {
        let work: Work
        let originalRequirements: Data
    }

    private let queue: SigningQueueCoordinator
    private let injector: ElleKitTweakInjector
    private let storage = APFSWorkspaceStorage()
    private let certificateReference: @MainActor @Sendable (UUID) throws -> String
    private let nativeGate = SigningPipeline().executionGate

    init(
        queue: SigningQueueCoordinator, injector: ElleKitTweakInjector,
        certificateReference: @escaping @MainActor @Sendable (UUID) throws -> String
    ) {
        self.queue = queue
        self.injector = injector
        self.certificateReference = certificateReference
    }

    func sign(
        package: AppPackage, identityID: SigningIdentity.ID, profile: ProvisioningProfile,
        configuration: SigningConfiguration
    ) async throws -> AppPackage {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let identifier = SigningBundlePolicy(configuration: configuration).identifier(for: package.bundleIdentifier)
        defer { storage.discard(root) }
        return try await queue.run(
            preflight: {
                guard profile.expiresAt > Date() else { throw VexSignError.provisioningProfileExpired }
                guard profile.matches(bundleIdentifier: identifier, deviceUDID: nil) else {
                    throw VexSignError.bundleIdentifierMismatch
                }
            },
            clone: { try await self.stage(package, in: root) },
            patch: {
                try await self.patch($0, package: package, identifier: identifier, configuration: configuration)
            },
            sign: {
                try await self.signAndPublish($0, package: package, identifier: identifier, identityID: identityID,
                                              profile: profile, configuration: configuration)
            }
        )
    }

    private func stage(_ package: AppPackage, in root: URL) throws -> Work {
        let staged = try storage.stage(package, in: root)
        try BundleExecutableAudit.requireSignable(staged.app)
        let previous = BundleSignature.read(bundleAt: staged.app).signer?.fingerprint
        if package.lifecycleState != .imported, previous == nil {
            throw VexSignError.signing("The previous build has no identifiable signing certificate.")
        }
        return Work(staged: staged, previousSigner: package.lifecycleState == .imported ? nil : previous)
    }

    private func patch(
        _ work: Work, package: AppPackage, identifier: String, configuration: SigningConfiguration
    ) async throws -> PatchedWork {
        let app = work.staged.app
        let files = FileManager.default
        var folders: [String] = []
        if configuration.stripAppExtensions { folders += ["PlugIns", "Extensions", "AppClips"] }
        if configuration.stripWatchApplication { folders.append("Watch") }
        for name in folders {
            let url = app.appendingPathComponent(name, isDirectory: true)
            if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
        }
        let policy = SigningBundlePolicy(configuration: configuration)
        let info = try SigningBundlePolicy.readInfo(in: app)
        try SigningBundlePolicy.writeInfo(policy.rewrite(info, identifier: identifier), in: app)
        if identifier != package.bundleIdentifier {
            for component in SigningPlan.make(appBundle: app).profileBoundComponents {
                let url = app.appendingPathComponent(component.path, isDirectory: true)
                var nested = try SigningBundlePolicy.readInfo(in: url)
                guard nested["CFBundleIdentifier"] is String else {
                    throw VexSignError.bundleIdentifierMismatch
                }
                for key in ["CFBundleIdentifier", "WKCompanionAppBundleIdentifier", "WKAppBundleIdentifier"] {
                    if let value = nested[key] as? String {
                        nested[key] = NestedBundleAudit.rewrittenIdentifier(value, from: package.bundleIdentifier, to: identifier)
                    }
                }
                if var extensionInfo = nested["NSExtension"] as? [String: Any],
                   var attributes = extensionInfo["NSExtensionAttributes"] as? [String: Any],
                   let watch = attributes["WKAppBundleIdentifier"] as? String {
                    attributes["WKAppBundleIdentifier"] = NestedBundleAudit.rewrittenIdentifier(
                        watch, from: package.bundleIdentifier, to: identifier
                    )
                    extensionInfo["NSExtensionAttributes"] = attributes
                    nested["NSExtension"] = extensionInfo
                }
                try SigningBundlePolicy.writeInfo(nested, in: url)
            }
        }
        let requirements = try SigningResolutionSession.requirements(in: app, options: .defaultOptions)
        let serialized = try PropertyListSerialization.data(fromPropertyList: requirements, format: .binary, options: 0)
        try await injector.apply(configuration.injectedTweaks, to: app)
        return PatchedWork(work: work, originalRequirements: serialized)
    }

    private func signAndPublish(
        _ patched: PatchedWork, package: AppPackage, identifier: String, identityID: UUID,
        profile: ProvisioningProfile, configuration: SigningConfiguration
    ) async throws -> AppPackage {
        let work = patched.work
        let reference = try await certificateReference(identityID)
        var options = Options.defaultOptions
        options.automaticallyResolveSigningIdentity = false
        options.autoRemoveUnsupportedExtensions = false
        let value = try PropertyListSerialization.propertyList(from: patched.originalRequirements, format: nil)
        guard let requirements = value as? [String: [String: Any]] else {
            throw SigningFileHandlerError.entitlementsUnreadable
        }
        let handler = ZsignHandler(appUrl: work.staged.app, options: options, certificateID: reference, executionGate: nativeGate)
        let policy = SigningBundlePolicy(configuration: configuration)
        handler.originalRequirements = requirements.mapValues { policy.sanitizeEntitlements($0, profile: profile) }
        let coordinator = queue
        try await handler.sign(expectedProfile: profile) { asset in
            if let previous = work.previousSigner, previous != asset.certificateFingerprint {
                throw VexSignError.signing("The selected certificate does not match the previous build.")
            }
            try await coordinator.requireContinuity(identifier: identifier, fingerprint: asset.certificateFingerprint)
        }
        var expectation = SignatureVerifier.Expectation.freshlySigned
        expectation.declaredBundleIdentifier = identifier
        expectation.assets = handler.verificationAssets
        try SignatureVerifier.verify(bundleAt: work.staged.app, expectation: expectation).requireVerified()
        guard let asset = expectation.assets["."],
              let certificateExpiry = BundleSignature.read(bundleAt: work.staged.app).signer?.notAfter else {
            throw VexSignError.serviceUnavailable
        }
        let entitlements = try asset.entitlements.mapValues(Self.entitlementValue)
        let result = try storage.publish(
            work.staged, source: package, identifier: identifier, displayName: configuration.customDisplayName ?? package.displayName,
            minimumOSVersion: configuration.minimumOSVersionOverride ?? package.minimumOSVersion,
            expiration: min(profile.expiresAt, certificateExpiry), signedEntitlements: entitlements
        )
        await coordinator.recordContinuity(identifier: identifier, fingerprint: asset.certificateFingerprint)
        return result
    }

    private static func entitlementValue(_ raw: Any) throws -> EntitlementValue {
        switch raw {
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .boolean(number.boolValue) }
            let type = String(cString: number.objCType)
            return type == "d" || type == "f" ? .real(number.doubleValue) : .integer(number.int64Value)
        case let value as String: return .string(value)
        case let value as Data: return .data(value)
        case let value as Date: return .date(value)
        case let value as [Any]: return .array(try value.map(entitlementValue))
        case let value as [String: Any]: return .dictionary(try value.mapValues(entitlementValue))
        default: throw VexSignError.signing("The signed capability data has an unsupported value.")
        }
    }
}
