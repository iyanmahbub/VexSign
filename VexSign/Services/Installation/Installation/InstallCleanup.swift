//  InstallCleanup.swift
//  VexSign

import Foundation

@MainActor
enum InstallCleanup {
	/// Kept for the toggles that were already shipped with these keys.
	static let deleteKey = CleanupManager.Key.deleteAfterInstall
	static let clearCacheKey = CleanupManager.Key.clearCache

	/// Parks the app until the install UI is gone.
	static func stage(_ app: AppInfoPresentable) {
		CleanupManager.shared.stage(app)
	}

	/// Runs every toggle in Settings → Auto Cleanup that applies to a finished install.
	static func flush() {
		CleanupManager.shared.flush()
	}

	/// Same sweep at cold launch, where a toast would be noise: a job killed mid-install left
	/// apps behind and they are removed quietly.
	static func flushOnLaunch() {
		CleanupManager.shared.flush(silent: true)
	}
}
