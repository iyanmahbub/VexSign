//  AutomationVisibility.swift
//  VexSign

import Foundation

enum AutomationVisibility {
	/// Whether a surface outside the UI may name, count, download or act on this app.
	///
	/// Rows without a UUID cannot be matched against the vault, so they stay visible:
	/// failing open here would hide unrelated apps from their owner. An empty UUID is
	/// treated the same way for the same reason.
	static func isVisible(uuid: String?, hiddenAppUUIDs: Set<String>) -> Bool {
		guard let uuid, !uuid.isEmpty else { return true }
		return !hiddenAppUUIDs.contains(uuid)
	}
}
