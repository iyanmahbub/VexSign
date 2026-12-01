//  SigningConfiguration.swift
//  VexSign

import Foundation

struct SigningConfiguration: Sendable, Codable, Identifiable, Hashable {
    let id: UUID
    let customBundleIdentifier: String?
    let customDisplayName: String?
    let stripAppExtensions: Bool
    let stripWatchApplication: Bool
    let stripUnsupportedAppGroups: Bool
    let enableFileSharing: Bool
    let enablePPQProtection: Bool
    let minimumOSVersionOverride: String?
    let injectedTweaks: [URL]
}
