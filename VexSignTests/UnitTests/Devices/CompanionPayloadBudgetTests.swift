//  CompanionPayloadBudgetTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

final class CompanionPayloadBudgetTests: XCTestCase {
    func testOversizedSnapshotIsNotPublishedOrDecoded() throws {
        let sample = CompanionSnapshot.placeholder
        let entries = Array(repeating: try XCTUnwrap(sample.library.first), count: 8_192)
        let oversized = CompanionSnapshot(status: sample.status, library: entries, updates: [], generatedAt: sample.generatedAt)
        XCTAssertNil(oversized.encodedForSharing())
        let data = try JSONEncoder().encode(oversized)
        XCTAssertGreaterThan(data.count, CompanionSnapshot.maximumPayloadBytes)
        XCTAssertNil(CompanionSnapshot.decodeShared(data))
    }
}
