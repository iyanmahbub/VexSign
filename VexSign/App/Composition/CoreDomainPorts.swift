//  CoreDomainPorts.swift
//  VexSign

import Foundation

struct CoreDomainPorts: Sendable {
    let archiveInspector: any ArchiveInspectingPort
    let preflightAuditor: any PreflightAuditingPort
    let certificateVault: any CertificateVaultPort
    let codeSigner: any CodeSigningPort
    let tweakInjector: any TweakInjectingPort
    let installationTransport: any InstallationTransportPort
    let repositorySync: any RepositorySyncPort
    let containerManager: any ContainerManagingPort

    /// Without concrete engines, operations fail without performing I/O.
    /// A preview may supply synthetic identity metadata without touching Keychain.
    static func unwired(
        previewIdentity: SigningIdentity? = nil,
        codeSigner: (any CodeSigningPort)? = nil,
        tweakInjector: (any TweakInjectingPort)? = nil,
        installationTransport: (any InstallationTransportPort)? = nil,
        repositorySync: (any RepositorySyncPort)? = nil,
        containerManager: (any ContainerManagingPort)? = nil
    ) -> Self {
        let adapter = UnwiredCoreAdapter(previewIdentity: previewIdentity)
        return Self(
            archiveInspector: adapter,
            preflightAuditor: adapter,
            certificateVault: adapter,
            codeSigner: codeSigner ?? adapter,
            tweakInjector: tweakInjector ?? adapter,
            installationTransport: installationTransport ?? adapter,
            repositorySync: repositorySync ?? adapter,
            containerManager: containerManager ?? adapter
        )
    }
}

private struct UnwiredCoreAdapter:
    ArchiveInspectingPort, PreflightAuditingPort, CertificateVaultPort,
    CodeSigningPort, TweakInjectingPort, InstallationTransportPort,
    RepositorySyncPort, ContainerManagingPort {
    let previewIdentity: SigningIdentity?

    func inspect(archiveAt _: URL) async throws -> AppPackage {
        try unavailable()
    }

    func audit(
        package _: AppPackage,
        identity _: SigningIdentity,
        profile _: ProvisioningProfile,
        configuration _: SigningConfiguration
    ) async throws -> PreflightReport {
        try unavailable()
    }

    func identities() async throws -> [SigningIdentity] {
        try Task.checkCancellation()
        guard let previewIdentity else { throw VexSignError.serviceUnavailable }
        return [previewIdentity]
    }

    func identity(id: SigningIdentity.ID) async throws -> SigningIdentity {
        try Task.checkCancellation()
        guard let previewIdentity else { throw VexSignError.serviceUnavailable }
        guard previewIdentity.id == id else { throw VexSignError.keychainItemNotFound }
        return previewIdentity
    }

    func sign(
        package _: AppPackage,
        identityID _: SigningIdentity.ID,
        profile _: ProvisioningProfile,
        configuration _: SigningConfiguration
    ) async throws -> AppPackage {
        try unavailable()
    }

    func inject(tweaks _: [URL], into _: AppPackage) async throws -> AppPackage {
        try unavailable()
    }

    func submitInstallation(of _: AppPackage) async throws {
        try unavailable() as Void
    }

    func sync(sourceURL _: URL, cached _: RepositoryFeed?) async throws -> RepositorySyncResult {
        try unavailable()
    }

    func createWorkspace(for _: AppPackage.ID) async throws -> UUID {
        try unavailable()
    }

    func removeWorkspace(id _: UUID) async throws {
        try unavailable() as Void
    }

    private func unavailable<Result>() throws -> Result {
        try Task.checkCancellation()
        throw VexSignError.serviceUnavailable
    }
}
