//  BackupRestorePlan.swift
//  VexSign

import Foundation

enum BackupRestorePlan {
	enum Decision: Equatable {
		/// Copy the payload in and register it.
		case restore
		/// A record for this item is already in the store; its files are left untouched.
		case skipAlreadyPresent
		/// The container does not hold this entry's files.
		case skipMissingPayload
		/// A directory is in the way that no record points at.
		case skipDestinationOccupied

		var shouldRestore: Bool { self == .restore }
	}

	static func decision(
		alreadyTracked: Bool,
		payloadPresent: Bool,
		destinationOccupied: Bool
	) -> Decision {
		if alreadyTracked { return .skipAlreadyPresent }
		if !payloadPresent { return .skipMissingPayload }
		if destinationOccupied { return .skipDestinationOccupied }
		return .restore
	}
}
