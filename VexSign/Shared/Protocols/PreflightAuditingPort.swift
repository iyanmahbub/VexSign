//  PreflightAuditingPort.swift
//  VexSign

import Foundation

protocol PreflightAuditingPort: Sendable {
    /// Reports compatibility without mutating the package or using private key material.
    func audit(
        package: AppPackage,
        identity: SigningIdentity,
        profile: ProvisioningProfile,
        configuration: SigningConfiguration
    ) async throws -> PreflightReport
}
