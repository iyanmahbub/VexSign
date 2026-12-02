//  LibraryMaintenancePolicyTests.swift
//  VexSign

import XCTest
@testable import VexSign

final class LibraryMaintenancePolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let leaf = String(repeating: "a", count: 64)
    private let tree = String(repeating: "b", count: 64)

    private func baseline(expiry: TimeInterval = 10, certificateExpiry: TimeInterval = 30, fingerprint: String? = nil,
                          digest: String = String(repeating: "c", count: 64), build: String = "7",
                          keychain: [String] = ["ABCDEFGHIJ.com.example.app"]) -> LibrarySigningBaseline {
        .init(fingerprint: fingerprint ?? leaf, profileUUID: UUID(), expiry: now.addingTimeInterval(expiry),
              certificateExpiry: now.addingTimeInterval(certificateExpiry), digest: digest, teamIdentifier: "ABCDEFGHIJ",
              applicationIdentifier: "ABCDEFGHIJ.com.example.app", keychainGroups: keychain, bundleIdentifier: "com.example.app",
              version: "1.2", build: build, provisionedDevices: [], isDevelopment: true)
    }

    func testRenewalRequiresSameLeafBuildKeychainAndLongerEffectiveValidity() throws {
        let old = baseline()
        let fresh = baseline(expiry: 20)
        XCTAssertNoThrow(try old.requireRenewal(fresh, profileUUID: fresh.profileUUID))
        XCTAssertThrowsError(try old.requireRenewal(baseline(expiry: 20, fingerprint: String(repeating: "f", count: 64)), profileUUID: nil))
        XCTAssertThrowsError(try old.requireRenewal(baseline(expiry: 20, build: "8"), profileUUID: nil))
        XCTAssertThrowsError(try old.requireRenewal(baseline(expiry: 20, keychain: []), profileUUID: nil))
        XCTAssertThrowsError(try old.requireRenewal(fresh, profileUUID: old.profileUUID))
        XCTAssertThrowsError(try old.requireRenewal(baseline(expiry: 20, certificateExpiry: 10), profileUUID: nil))
        XCTAssertThrowsError(try old.requireRenewal(baseline(expiry: 10), profileUUID: nil))
    }

    func testStagedCopyRejectsChangedProfileBytesBundleContentAndExpiredAuthorization() throws {
        let approved = baseline()
        let constraint = approved.installationConstraint(target: .localOTA, bundleFingerprint: tree)
        XCTAssertNoThrow(try approved.requireStagedCopy(constraint, bundleFingerprint: tree, now: now))
        XCTAssertThrowsError(try baseline(digest: String(repeating: "e", count: 64)).requireStagedCopy(constraint, bundleFingerprint: tree, now: now))
        XCTAssertThrowsError(try approved.requireStagedCopy(constraint, bundleFingerprint: leaf, now: now))
        XCTAssertThrowsError(try approved.requireStagedCopy(constraint, bundleFingerprint: tree, now: now.addingTimeInterval(10)))
    }

    func testOriginalBudgetPrunesOldestAcrossCopiesWithoutChargingOversizedEntry() {
        let entries = [
            OriginalIPAStore.Entry(url: URL(fileURLWithPath: "/old"), bytes: 4, lastUsed: now),
            .init(url: URL(fileURLWithPath: "/new"), bytes: 3, lastUsed: now.addingTimeInterval(1)),
            .init(url: URL(fileURLWithPath: "/too-large"), bytes: 7, lastUsed: now.addingTimeInterval(2))
        ]
        XCTAssertEqual(OriginalIPAStore.leastRecentlyUsed(entries, within: 6).map(\.url.lastPathComponent), ["old", "too-large"])
        XCTAssertEqual(OriginalIPAStore.leastRecentlyUsed(entries, within: 0).count, entries.count)
    }

    func testOriginalStorePreservesOnlyOptedInBytesAndClearsWithoutTouchingApps() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let row = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let app = row.appendingPathComponent("Fixture.app", isDirectory: true)
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        let input = root.appendingPathComponent("imported.ipa")
        let bytes = Data("original bytes".utf8)
        try bytes.write(to: input)
        let disabled = OriginalIPAStore(roots: [root], preferences: { .init(enabled: false, limit: 0) })
        disabled.retainImport(input, in: row)
        XCTAssertFalse(disabled.contains(in: row))
        XCTAssertTrue(fm.fileExists(atPath: input.path))
        let enabled = OriginalIPAStore(roots: [root], preferences: { .init(enabled: true, limit: 20) })
        enabled.retainImport(input, in: row)
        XCTAssertTrue(enabled.contains(in: row))
        XCTAssertFalse(fm.fileExists(atPath: input.path))
        let staged = root.appendingPathComponent("staged.ipa")
        try enabled.stage(from: row, to: staged)
        XCTAssertEqual(try Data(contentsOf: staged), bytes)
        disabled.enforceLimit()
        XCTAssertFalse(enabled.contains(in: row))
        XCTAssertTrue(fm.fileExists(atPath: app.path))
        XCTAssertEqual(try Data(contentsOf: staged), bytes, "Eviction cannot change an owned stage")
        XCTAssertThrowsError(try enabled.stage(from: row, to: root.appendingPathComponent("missing.ipa")))
    }

    func testLegacyOrDifferentLeafOCSPCannotProveSignerRevocation() throws {
        let verdict = CertificateRevocationSnapshot(status: .revoked, detail: "test", checkedAt: now, certificateFingerprint: leaf)
        XCTAssertTrue(verdict.matchesSigner(leaf))
        XCTAssertFalse(verdict.matchesSigner(tree))
        let legacy = CertificateRevocationSnapshot(status: .revoked, detail: "test", checkedAt: now)
        let decoded = try JSONDecoder().decode(CertificateRevocationSnapshot.self, from: JSONEncoder().encode(legacy))
        XCTAssertFalse(decoded.matchesSigner(leaf))
    }

}
