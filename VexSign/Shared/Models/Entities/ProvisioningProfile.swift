//  ProvisioningProfile.swift
//  VexSign

import Foundation

// MARK: - Certificate (Mobileprovision file)
struct Certificate: Codable {
	var AppIDName: String
	var ApplicationIdentifierPrefix: [String]?
	var CreationDate: Date
	var Platform: [String]
	var IsXcodeManaged: Bool?
	var DeveloperCertificates: [Data]?
	var derEncodedProfile: Data?
	var PPQCheck: Bool?
	var Entitlements: [String: AnyCodable]?
	var ExpirationDate: Date
	var Name: String
	var ProvisionsAllDevices: Bool?
	var ProvisionedDevices: [String]?
	var TeamIdentifier: [String]
	var TeamName: String
	var TimeToLive: Int
	var UUID: String
	var Version: Int

	enum CodingKeys: String, CodingKey {
		case AppIDName,
             ApplicationIdentifierPrefix,
             ProvisionsAllDevices,
			 CreationDate,
			 Platform,
			 IsXcodeManaged,
			 DeveloperCertificates,
			 PPQCheck,
			 Entitlements,
			 ExpirationDate,
			 Name,
			 ProvisionedDevices,
			 TeamIdentifier,
			 TeamName,
			 TimeToLive,
			 UUID,
			 Version
		case derEncodedProfile = "DER-Encoded-Profile"
	}
}


struct ProvisioningProfile: Sendable, Codable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let teamID: String
    let appIDPrefix: String
    let bundleIdentifierPattern: String
    let isWildcard: Bool
    let provisionedDeviceUDIDs: Set<String>
    let entitlements: [String: EntitlementValue]
    let expiresAt: Date

    /// Checks current identifier and device eligibility, not profile authenticity.
    /// A supplied device must be explicitly listed; nil requests an identifier-only check.
    func matches(bundleIdentifier: String, deviceUDID: String?) -> Bool {
        matches(bundleIdentifier: bundleIdentifier, deviceUDID: deviceUDID, at: Date())
    }

    /// Evaluates eligibility against a fixed instant for callers sharing a validation clock.
    func matches(bundleIdentifier: String, deviceUDID: String?, at instant: Date) -> Bool {
        guard instant < expiresAt, Self.isValidIdentifier(bundleIdentifier) else { return false }
        if let deviceUDID {
            guard !deviceUDID.isEmpty, provisionedDeviceUDIDs.contains(deviceUDID) else { return false }
        }
        guard isWildcard else { return bundleIdentifier == bundleIdentifierPattern }
        guard bundleIdentifierPattern.hasSuffix(".*") else { return false }
        let namespace = String(bundleIdentifierPattern.dropLast(2))
        return Self.isValidIdentifier(namespace) && bundleIdentifier.hasPrefix(namespace + ".")
    }

    private static func isValidIdentifier(_ identifier: String) -> Bool {
        !identifier.isEmpty && identifier.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { component in
            !component.isEmpty && component.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
            }
        }
    }
}
