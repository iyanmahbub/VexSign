//  CompanionModels.swift
//  VexSign

import Foundation

// MARK: - Status

/// Mirrors `APIStatus` in WebManagerServer+API.swift.
struct CompanionStatus: Codable, Equatable, Sendable {
	let certValid: Bool
	let certName: String?
	let certExpiry: String?
	let certDaysRemaining: Int?
	let certRevoked: Bool
	let certPPQLess: Bool?
	let installedApps: Int
	let signedApps: Int
	let pendingUpdates: Int
	let storageFree: Int64?

	/// "30d" / "—" for the big countdown label.
	var certLabel: String {
		guard let days = certDaysRemaining else { return "—" }
		return days <= 0 ? "0d" : "\(days)d"
	}

	var certSummary: String {
		if certRevoked { return "Revoked" }
		guard let days = certDaysRemaining else { return "No certificate" }
		if days <= 0 { return "Expired" }
		if days == 1 { return "Expires tomorrow" }
		return "Expires in \(days) days"
	}
}

// MARK: - Library / updates

/// Mirrors `APILibraryEntry`.
struct CompanionLibraryEntry: Codable, Equatable, Sendable, Identifiable {
	var id: String { bundleID + version }
	let name: String
	let bundleID: String
	let version: String
	let size: Int
	let signed: Bool

	var sizeLabel: String {
		ByteCountFormatter.string(fromByteCount: Int64(max(size, 0)), countStyle: .file)
	}
}

/// Mirrors `APIUpdateEntry`.
struct CompanionUpdateEntry: Codable, Equatable, Sendable, Identifiable {
	var id: String { bundleID }
	let name: String
	let bundleID: String
	let installedVersion: String?
	let availableVersion: String?
}

// MARK: - Snapshot

/// Everything a companion renders in one value: what the iPhone app publishes,
/// and what the Web Manager serves in three calls.
struct CompanionSnapshot: Codable, Equatable, Sendable {
	let status: CompanionStatus
	let library: [CompanionLibraryEntry]
	let updates: [CompanionUpdateEntry]
	let generatedAt: Date

	/// Used by previews and by the watch widget before the first real payload.
	static var placeholder: CompanionSnapshot {
		CompanionSnapshot(
			status: CompanionStatus(
				certValid: true,
				certName: "Development",
				certExpiry: nil,
				certDaysRemaining: 42,
				certRevoked: false,
				certPPQLess: false,
				installedApps: 12,
				signedApps: 9,
				pendingUpdates: 3,
				storageFree: 8_400_000_000
			),
			library: [
				CompanionLibraryEntry(name: "Sample App", bundleID: "com.example.app", version: "1.0", size: 24_500_000, signed: true)
			],
			updates: [
				CompanionUpdateEntry(name: "Sample App", bundleID: "com.example.app", installedVersion: "1.0", availableVersion: "1.1")
			],
			generatedAt: Date()
		)
	}

	/// WatchConnectivity carries `[String: Any]`, so the snapshot travels as JSON
	/// bytes under one key rather than a hand-maintained dictionary.
	static let contextKey = "com.vexsign.companion.snapshot"
	static let maximumPayloadBytes = 256 * 1024

	func encodedForSharing() -> Data? {
		guard let data = try? JSONEncoder().encode(self), data.count <= Self.maximumPayloadBytes else { return nil } // try? ok: an unavailable snapshot is not published
		return data
	}

	static func decodeShared(_ data: Data) -> Self? {
		guard data.count <= maximumPayloadBytes else { return nil }
		return try? JSONDecoder().decode(Self.self, from: data) // try? ok: malformed snapshots are discarded
	}

	var contextRepresentation: [String: Any] {
		guard let data = encodedForSharing() else { return [:] }
		return [Self.contextKey: data]
	}

	static func snapshot(from context: [String: Any]) -> CompanionSnapshot? {
		guard let data = context[contextKey] as? Data else { return nil }
		return decodeShared(data)
	}
}

// MARK: - Commands

/// What a companion may ask the iPhone to do. Handled in `CompanionBridge`,
/// which routes each one to the same manager the matching App Intent uses.
enum CompanionCommand: String, Codable, CaseIterable {
	case refreshSources
	case checkCertificates
	case updateAll
	case cleanNow

	var title: String {
		switch self {
		case .refreshSources: return "Refresh repositories"
		case .checkCertificates: return "Check certificates"
		case .updateAll: return "Update all apps"
		case .cleanNow: return "Clean now"
		}
	}

	static let contextKey = "com.vexsign.companion.command"
}
