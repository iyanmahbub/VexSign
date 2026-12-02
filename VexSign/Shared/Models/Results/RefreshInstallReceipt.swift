//  RefreshInstallReceipt.swift
//  VexSign

import Foundation

enum RefreshInstallTarget: Equatable, Sendable {
    case localOTA
    case paired(selectionID: UUID, bindingSHA256: String)

    var method: InstallMethodKind {
        switch self {
        case .localOTA: .server
        case .paired: .idevice
        }
    }

    var hasPairedSelection: Bool {
        guard case .paired(_, let digest) = self else { return false }
        return RefreshInstallConstraint.isDigest(digest)
    }
}

struct RefreshInstallConstraint: Equatable, Sendable {
    let target: RefreshInstallTarget
    let profileDigest: String
    let bundleFingerprint: String
    let certificateFingerprint: String
    let bundleIdentifier: String
    let version: String
    let build: String

    static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

struct RefreshInstallReceipt: Equatable, Sendable {
    let taskID: String
    let artifactID: String
    let constraint: RefreshInstallConstraint
    let verification: AccountRefreshVerification
    var packageSHA256: String? = nil
}
