//  CertificateSelfHealChoice.swift
//  VexSign

import Foundation

/// Used only among already-authenticated compatible candidates. A current GOOD
/// OCSP answer ranks above Unknown; Unknown does not masquerade as a verdict.
enum CertificateSelfHealChoice {
    struct Candidate: Equatable, Sendable {
        let id: String
        let compatible: Bool
        let expiresAt: Date
        let revocation: CertificateRevocationSnapshot?

        func isEligible(at now: Date) -> Bool {
            compatible && expiresAt > now && revocation?.status != .revoked
        }

        func isVerified(at now: Date) -> Bool {
            revocation?.status == .signed && revocation?.isFresh(now: now) == true
        }
    }

    static func prefers(_ lhs: Candidate, to rhs: Candidate, at now: Date) -> Bool {
        if lhs.isEligible(at: now) != rhs.isEligible(at: now) { return lhs.isEligible(at: now) }
        if lhs.isVerified(at: now) != rhs.isVerified(at: now) { return lhs.isVerified(at: now) }
        if lhs.expiresAt != rhs.expiresAt { return lhs.expiresAt > rhs.expiresAt }
        return lhs.id < rhs.id
    }
}
