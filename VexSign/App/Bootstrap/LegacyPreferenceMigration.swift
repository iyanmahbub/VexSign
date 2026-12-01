//  LegacyPreferenceMigration.swift
//  VexSign
//
//  Pure, injectable upgrade step for non-secret preferences. It never deletes
//  a key and never overwrites a value already owned by VexSign, so an upgrade
//  (or a retry after an interrupted launch) is safe and deterministic.

import Foundation

enum LegacyPreferenceMigration {
    struct KeyPair {
        let legacy: String
        let current: String
    }

    /// Preference keys used by earlier builds, mapped to their VexSign key.
    static let pairs: [KeyPair] = [
        KeyPair(legacy: "app.selectedCert", current: "vexsign.selectedCert"),
        KeyPair(legacy: "App.serverMethod", current: "VexSign.serverMethod"),
        KeyPair(legacy: "App.backgroundDownloadHeaderStartState", current: "VexSign.backgroundDownloadHeaderStartState"),
        KeyPair(legacy: "App.showDownloadHeaderInSourcesTab", current: "VexSign.showDownloadHeaderInSourcesTab"),
        KeyPair(legacy: "App.downloadDisplayMode", current: "VexSign.downloadDisplayMode"),
        KeyPair(legacy: "App.sourcesShowUpdatesAsTab", current: "VexSign.sourcesShowUpdatesAsTab"),
        KeyPair(legacy: "App.downloadOverlayTheme", current: "VexSign.downloadOverlayTheme"),
        KeyPair(legacy: "App.dynamicOverlaySize", current: "VexSign.dynamicOverlaySize"),
        KeyPair(legacy: "App.userInterfaceStyle", current: "VexSign.userInterfaceStyle"),
        KeyPair(legacy: "App.onboardingCompleted", current: "VexSign.onboardingCompleted")
    ]

    /// - Returns: the current keys whose values were adopted in this call.
    @discardableResult
    static func migrate(in defaults: UserDefaults) -> [String] {
        var migrated: [String] = []
        for pair in pairs {
            guard defaults.object(forKey: pair.current) == nil,
                  let legacyValue = defaults.object(forKey: pair.legacy) else { continue }
            defaults.set(legacyValue, forKey: pair.current)
            migrated.append(pair.current)
        }
        return migrated
    }
}
