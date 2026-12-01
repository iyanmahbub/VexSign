//  SigningIdentity.swift
//  VexSign

import Foundation

struct SigningIdentity: Sendable, Codable, Identifiable, Hashable {
    enum RevocationState: String, Sendable, Codable, Hashable {
        case unknown, notRevoked, revoked
    }

    enum Provenance: String, Sendable, Codable, Hashable {
        case imported, local, managed
    }

    let id: UUID
    let commonName: String
    let teamID: String
    let teamName: String?
    let organization: String?
    let serialNumber: String
    let issuedAt: Date
    let expiresAt: Date
    let revocationState: RevocationState
    let provenance: Provenance
}
