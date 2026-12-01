//  WatchSnapshotStore.swift
//  VexSign

import Foundation

enum WatchSnapshotStore {
	static let appGroupIdentifier = "group.com.vexsign.watch"
	static let snapshotKey = "VexSign.watch.snapshot"

	static var sharedDefaults: UserDefaults? {
		UserDefaults(suiteName: appGroupIdentifier)
	}

	/// Returns false when the app group is unavailable (a build without the
	/// entitlement), so the caller can log it instead of failing silently.
	@discardableResult
	static func store(_ snapshot: CompanionSnapshot) -> Bool {
		guard let defaults = sharedDefaults,
		      let data = snapshot.encodedForSharing()
		else { return false }
		defaults.set(data, forKey: snapshotKey)
		return true
	}

	static func load() -> CompanionSnapshot? {
		guard let defaults = sharedDefaults,
		      let data = defaults.data(forKey: snapshotKey)
		else { return nil }
		return CompanionSnapshot.decodeShared(data)
	}

	static func clear() {
		sharedDefaults?.removeObject(forKey: snapshotKey)
	}
}
