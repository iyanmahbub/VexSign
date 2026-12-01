//  StorageConcurrency.swift
//  VexSign

import Foundation
import OSLog

enum StorageConcurrency {
	/// Call at the top of anything that touches the main-queue `viewContext`
	/// synchronously. Off-main, the call is logged with the function and the
	/// source location that made it, so the guilty caller is in the log rather
	/// than in a crash report three screens later.
	static func requireMainQueue(
		function: StaticString = #function,
		file: StaticString = #fileID,
		line: UInt = #line
	) {
		guard !Thread.isMainThread else { return }
		Logger.misc.error(
			"Storage.\(function, privacy: .public) ran off the main queue (\(file, privacy: .public):\(line, privacy: .public)); writes belong on the write context."
		)
		#if DEBUG
		// Also on stderr: `Logger` output lives in the unified log, which a CI
		// run cannot read back, and this line is only interesting when it is
		// followed by a Core Data assertion a hundred lines later.
		NSLog("VexSign storage: %@ ran off the main queue (%@:%lu)", "\(function)", "\(file)", line)
		#endif
	}
}
