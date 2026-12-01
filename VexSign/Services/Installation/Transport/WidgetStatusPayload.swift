//  WidgetStatusPayload.swift
//  VexSign

import Foundation
import SwiftUI

struct WidgetStatusPayload: Codable, Equatable, Sendable {
	/// Days until the active certificate expires; nil when no certificate exists.
	var certDaysRemaining: Int?
	/// Display name of the certificate the countdown belongs to.
	var certName: String?
	/// True when the active certificate was reported revoked.
	var certRevoked: Bool
	/// Apps a source has a newer version of.
	var pendingUpdates: Int
	/// Everything in the library.
	var installedCount: Int
	/// Signed subset of the library.
	var signedCount: Int
	/// Free space left for VexSign, in bytes.
	var availableBytes: Int64?
	var lastUpdated: Date

	// MARK: Sharing

	static let appGroupIdentifier = "group.com.vexsign.app"
	private static let maximumPayloadBytes = 8 * 1024
	static let defaultsKey = "VexSign.widgetStatusPayload"
	static let downloadControlKey = "VexSign.downloadControlCommand"
    static let controlKey = "VexSign.widgetControlCommand"

	static var sharedDefaults: UserDefaults? {
		UserDefaults(suiteName: appGroupIdentifier)
	}

	/// Writes the payload into the app group. Returns false when the group is
	/// unavailable (e.g. a build without the entitlement), so callers can log it.
	@discardableResult
	func store() -> Bool {
		guard let defaults = Self.sharedDefaults else { return false }
		guard let data = try? JSONEncoder().encode(self), data.count <= Self.maximumPayloadBytes else { return false }
		defaults.set(data, forKey: Self.defaultsKey)
		return true
	}

	static func load() -> WidgetStatusPayload? {
		guard
			let defaults = sharedDefaults,
			let data = defaults.data(forKey: defaultsKey), data.count <= maximumPayloadBytes
		else { return nil }
		return try? JSONDecoder().decode(WidgetStatusPayload.self, from: data)
	}

	static func clear() {
		sharedDefaults?.removeObject(forKey: defaultsKey)
	}

	/// Live Activity intents execute in the widget extension process. A Darwin
	/// notification cannot safely carry the command back into the app, so the
	/// shared app group is used as a tiny one-shot command mailbox.
	static func requestDownloadControl(_ command: String) {
		sharedDefaults?.set(command, forKey: downloadControlKey)
		sharedDefaults?.synchronize()
	}

	static func consumeDownloadControl() -> String? {
		guard let defaults = sharedDefaults,
		      let command = defaults.string(forKey: downloadControlKey)
		else { return nil }
		defaults.removeObject(forKey: downloadControlKey)
		return command
	}

    /// One-shot command mailbox for the Control Center and Lock Screen controls
    /// (`VexSignControlWidget`). The control performs in the widget extension
    /// process, so the request is handed to the app through the shared app
    /// group; `AppLifecycleCoordinator` applies it on activation.
    static func requestControl(_ command: String) {
        sharedDefaults?.set(command, forKey: controlKey)
        sharedDefaults?.synchronize()
    }

    static func consumeControl() -> String? {
        guard let defaults = sharedDefaults,
              let command = defaults.string(forKey: controlKey)
        else { return nil }
        defaults.removeObject(forKey: controlKey)
        return command
    }

	/// Shown in the gallery and in previews before the app has written anything.
	static var placeholder: WidgetStatusPayload {
		WidgetStatusPayload(
			certDaysRemaining: 30,
			certName: "Certificate",
			certRevoked: false,
			pendingUpdates: 3,
			installedCount: 12,
			signedCount: 8,
			availableBytes: 4_300_000_000,
			lastUpdated: Date()
		)
	}

	// MARK: Presentation

	/// Red inside a week, orange inside a month, green otherwise.
	var certTint: Color {
		if certRevoked { return .red }
		guard let days = certDaysRemaining else { return .secondary }
		if days < 7 { return .red }
		if days < 30 { return .orange }
		return .green
	}

	var updatesTint: Color {
		pendingUpdates > 0 ? .orange : .secondary
	}

	var certLabel: String {
		guard let days = certDaysRemaining else { return "—" }
		return days <= 0 ? "0d" : "\(days)d"
	}

	var isStale: Bool {
		Date().timeIntervalSince(lastUpdated) > 60 * 60 * 24
	}
}
