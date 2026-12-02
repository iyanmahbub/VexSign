//  LibraryMaintenanceProviding.swift
//  VexSign

import Foundation

struct OriginalIPAPreferences: Sendable {
    static let enabledKey = "VexSign.library.keepOriginalIPAs"
    static let limitKey = "VexSign.library.originalIPAStorageLimit"
    static let defaultLimit = 1_500_000_000
    static let limits = [500_000_000, 1_000_000_000, defaultLimit, 2_000_000_000, 3_000_000_000, 5_000_000_000]

    let enabled: Bool
    let limit: Int64

    static func stored(_ defaults: UserDefaults = .standard) -> Self {
        let saved = defaults.integer(forKey: limitKey)
        return Self(enabled: defaults.bool(forKey: enabledKey), limit: Int64(limits.contains(saved) ? saved : defaultLimit))
    }
}

enum PriorSigningIdentity: Sendable {
    case none, pinned(String), missing
}

@MainActor
protocol LibraryMaintenanceProviding: Sendable {
    func priorIdentity(_ reference: LibraryAppReference) -> PriorSigningIdentity
    func hasOriginal(_ reference: LibraryAppReference) -> Bool
    func enforceOriginalsLimit() async
    func refresh(_ reference: LibraryAppReference) async throws -> RefreshInstallReceipt
    func accountRefreshRequest(_ reference: LibraryAppReference, device: String, team: String,
                               requireOriginal: Bool) async throws -> AccountRefreshRequest
    func signAccountRefresh(_ request: AccountRefreshRequest, handoff: AccountRefreshHandoff,
                            requireOriginal: Bool) async throws -> AccountRefreshSignedArtifact
    func submitAccountRefresh(_ artifact: AccountRefreshSignedArtifact, request: AccountRefreshRequest) async throws -> RefreshInstallReceipt
    func selfHeal(_ reference: LibraryAppReference) async throws -> LibraryAppRecord
}

enum LibraryMaintenanceError: LocalizedError {
    case originalUnavailable, originalNeedsCustomization, identityUnavailable, sourceMismatch, newerProfileRequired, noReplacement, installRoute, locked
    case installReadiness(String)

    var errorDescription: String? {
        switch self {
        case .originalUnavailable: "The original IPA is not retained. Enable Keep Originals for Refresh and import the IPA again."
        case .originalNeedsCustomization: "The original needs customization that cannot be replayed automatically. Re-sign manually with the same identity and review the result before installing."
        case .identityUnavailable: "The previous signing identity is unavailable or revoked. An in-place update cannot silently switch certificates. Review the signing identity in Library."
        case .sourceMismatch: "This package no longer matches the app’s signing identity, identifier or build. No installation was submitted."
        case .newerProfileRequired: "Refresh needs a later-expiring profile for the same certificate and bundle ID. Renew it in Apple Account or import the renewed profile, then try again."
        case .noReplacement: "No compatible replacement certificate and profiles could sign this app. Import a valid identity and try Self-Heal again."
        case .installReadiness(let reason): reason
        case .locked: "Unlock this Library app in VexSign before refreshing or re-signing it."
        case .installRoute: "Choose a native installation method before refreshing this app in place."
        }
    }
}
