//  CertificateVaultPort.swift
//  VexSign

import Foundation

protocol CertificateVaultPort: Sendable {
    /// Lists identity metadata without returning private keys or passwords.
    func identities() async throws -> [SigningIdentity]

    /// Resolves an opaque identity reference or throws if it is unavailable.
    func identity(id: SigningIdentity.ID) async throws -> SigningIdentity
}
