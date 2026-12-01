//  AsyncWait.swift
//  VexSign

import Foundation
import XCTest

enum AsyncWait {
	/// Polls `condition` until it holds. Fails the calling test after `timeout`.
	///
	/// `message` names what was waited for, so a timeout says which expectation broke.
	static func until(
		_ message: String = "a condition",
		timeout: TimeInterval = 5,
		file: StaticString = #filePath,
		line: UInt = #line,
		_ condition: () -> Bool
	) async throws {
		let deadline = Date().addingTimeInterval(timeout)
		while Date() < deadline {
			if condition() { return }
			try await Task.sleep(nanoseconds: 10_000_000)
		}
		XCTFail("Timed out after \(timeout)s waiting for \(message)", file: file, line: line)
		throw WaitTimeout()
	}

	/// A settle window for an assertion that something must *not* happen.
	static func settle(_ duration: Duration = .milliseconds(300)) async {
		do {
			try await Task.sleep(for: duration)
		} catch {
			// A cancelled test wait is the test ending, not a failure of the code under test.
		}
	}

	struct WaitTimeout: Error {}
}
