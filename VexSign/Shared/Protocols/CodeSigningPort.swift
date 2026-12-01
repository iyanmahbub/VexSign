//  CodeSigningPort.swift
//  VexSign

import Foundation

protocol CodeSigningPort: Sendable {
    /// Signs a staged copy using a vault reference; leaves the input unchanged on failure or cancellation.
    func sign(
        package: AppPackage,
        identityID: SigningIdentity.ID,
        profile: ProvisioningProfile,
        configuration: SigningConfiguration
    ) async throws -> AppPackage
}
