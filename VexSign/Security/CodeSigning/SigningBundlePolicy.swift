//  SigningBundlePolicy.swift
//  VexSign

import Foundation

struct SigningBundlePolicy {
    let configuration: SigningConfiguration

    func identifier(for original: String) -> String {
        let base = configuration.customBundleIdentifier ?? original
        guard configuration.enablePPQProtection else { return base }
        // A configuration keeps one namespace across updates; a new configuration gets another.
        let suffix = ".p" + configuration.id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return base.hasSuffix(suffix) ? base : base + suffix
    }

    func rewrite(_ info: [String: Any], identifier: String) throws -> [String: Any] {
        var values = info
        values["CFBundleIdentifier"] = identifier
        if let name = configuration.customDisplayName {
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw VexSignError.invalidInput("The app display name must not be empty.")
            }
            values["CFBundleDisplayName"] = name
            values["CFBundleName"] = name
        }
        if let version = configuration.minimumOSVersionOverride {
            let pieces = version.split(separator: ".", omittingEmptySubsequences: false)
            guard (1...3).contains(pieces.count), pieces.allSatisfy({
                !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } && UInt16($0) != nil
            }), let major = pieces.first, UInt16(major) != 0 else {
                throw VexSignError.invalidInput("Enter a numeric minimum OS version.")
            }
            values["MinimumOSVersion"] = version
        }
        if configuration.enableFileSharing {
            values["UIFileSharingEnabled"] = true
            values["LSSupportsOpeningDocumentsInPlace"] = true
        }
        return values
    }

    func sanitizeEntitlements(_ original: [String: Any], profile: ProvisioningProfile) -> [String: Any] {
        var values = original
        let containerKeys = [
            "com.apple.developer.icloud-container-identifiers",
            "com.apple.developer.icloud-container-development-container-identifiers",
            "com.apple.developer.ubiquity-container-identifiers"
        ]
        for key in containerKeys {
            guard let entries = values[key] as? [String] else { continue }
            let retained = entries.filter { Self.isConcreteContainer($0) }
            values[key] = retained.isEmpty ? nil : retained
        }
        let storeKey = "com.apple.developer.ubiquity-kvstore-identifier"
        if let value = values[storeKey] as? String, !Self.isConcreteContainer(value) {
            values.removeValue(forKey: storeKey)
        }
        if configuration.stripUnsupportedAppGroups,
           let requested = values["com.apple.security.application-groups"] as? [String] {
            let declared = profile.entitlements["com.apple.security.application-groups"]
            let allowed: [EntitlementValue]
            if case let .array(groups)? = declared { allowed = groups } else { allowed = [] }
            let retained = requested.filter { allowed.contains(.string($0)) }
            values["com.apple.security.application-groups"] = retained.isEmpty ? nil : retained
        }
        return values
    }

    private static func isConcreteContainer(_ value: String) -> Bool {
        !value.isEmpty && !value.contains("*") && !value.contains("$(") && !value.contains("${")
    }

    static func readInfo(in bundle: URL) throws -> [String: Any] {
        let data = try CertificateInputReader.read(bundle.appendingPathComponent("Info.plist"))
        guard let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw SigningFileHandlerError.infoPlistNotFound
        }
        return info
    }

    static func writeInfo(_ info: [String: Any], in bundle: URL) throws {
        let bytes = try PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0)
        try bytes.write(to: bundle.appendingPathComponent("Info.plist"), options: .atomic)
    }
}
