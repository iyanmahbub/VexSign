//  CoreDomainTests.swift
//  VexSign

import Foundation
import Security
import XCTest
@testable import VexSign

final class CoreDomainTests: XCTestCase {
    private let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)

    func testTypedErrorsHaveActionableDescriptions() {
        XCTAssertEqual(VexSignError.corruptedArchive.localizedDescription, "The archive is corrupted.")
        XCTAssertEqual(VexSignError.invalidPKCS12Password.localizedDescription, "The certificate password is incorrect.")
        XCTAssertEqual(VexSignError.certificateExpired.localizedDescription, "The signing certificate has expired.")
        XCTAssertEqual(VexSignError.installationRejected.localizedDescription, "The device rejected the installation.")
        XCTAssertNotEqual(VexSignError.invalidMachOHeader, VexSignError.encryptedBinaryUnsupported)
        XCTAssertEqual(VexSignError.checksumVerificationFailed.code, .downloadIntegrityFailed)
    }

    func testExactProfileRequiresExactIdentifier() {
        let profile = makeProfile(pattern: "com.example.sample", wildcard: false)
        XCTAssertTrue(profile.matches(bundleIdentifier: "com.example.sample", deviceUDID: nil, at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: "com.example.sample.widget", deviceUDID: nil, at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: "com.example.other", deviceUDID: nil, at: referenceDate))
    }

    func testWildcardRequiresNamespaceAndNonemptySuffix() {
        let profile = makeProfile(pattern: "com.example.*", wildcard: true)
        XCTAssertTrue(profile.matches(bundleIdentifier: "com.example.sample.widget", deviceUDID: nil, at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: "com.example", deviceUDID: nil, at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: "com.example.", deviceUDID: nil, at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: "com.examples.sample", deviceUDID: nil, at: referenceDate))
        let malformed = makeProfile(pattern: "com.*.sample.*", wildcard: true)
        XCTAssertFalse(malformed.matches(bundleIdentifier: "com.example.sample.widget", deviceUDID: nil, at: referenceDate))
    }

    func testDeviceBindingAndExpirationBoundary() {
        let profile = makeProfile(pattern: "com.example.*", wildcard: true)
        let bundleID = "com.example.sample"
        XCTAssertTrue(profile.matches(bundleIdentifier: bundleID, deviceUDID: "fixture-device", at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: bundleID, deviceUDID: "other-device", at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: bundleID, deviceUDID: "", at: referenceDate))
        XCTAssertFalse(profile.matches(bundleIdentifier: bundleID, deviceUDID: nil, at: profile.expiresAt))
        XCTAssertFalse(profile.matches(bundleIdentifier: bundleID, deviceUDID: nil, at: profile.expiresAt.addingTimeInterval(1)))
    }

    func testPackageRoundTripsWithTypedEntitlements() throws {
        let package = AppPackage(
            id: UUID(), bundleIdentifier: "com.example.sample", displayName: "Sample", version: "2.1",
            buildNumber: "14", minimumOSVersion: "17.0", architectures: ["arm64"],
            entitlements: ["fixture": .dictionary(["enabled": .boolean(true), "groups": .array([.string("group.sample")])])],
            fileSizeBytes: 14_336, sha256: String(repeating: "ab", count: 32),
            archiveURL: URL(fileURLWithPath: "/tmp/fixture.ipa"), expirationDate: referenceDate, lifecycleState: .signed
        )
        let encoded = try JSONEncoder().encode(package)
        let decoded = try JSONDecoder().decode(AppPackage.self, from: encoded)
        XCTAssertEqual(decoded, package)
        XCTAssertEqual(Set([decoded, package]).count, 1)
    }

    @MainActor
    func testContainerAcceptsPreviewPortsAndFailsClosedWithoutAnEngine() async throws {
        let identity = SigningIdentity(
            id: UUID(), commonName: "Preview", teamID: "FIXTURE", teamName: nil, organization: nil,
            serialNumber: "00", issuedAt: referenceDate, expiresAt: referenceDate.addingTimeInterval(3600),
            revocationState: .unknown, provenance: .imported
        )
        let container = AppContainer.makeLiveGraph(core: .unwired(previewIdentity: identity))
        let identities = try await container.core.certificateVault.identities()
        XCTAssertEqual(identities, [identity])
        let resolved = try await container.core.certificateVault.identity(id: identity.id)
        XCTAssertEqual(resolved, identity)
        do {
            _ = try await container.core.archiveInspector.inspect(archiveAt: URL(fileURLWithPath: "/tmp/fixture.ipa"))
            XCTFail("An unwired inspector must not report success.")
        } catch let error as VexSignError {
            XCTAssertEqual(error, .serviceUnavailable)
        }
    }

    func testBootstrapPurgesOnlyOrphanWorkspacesAndDoesNotSweepTwice() async throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? files.removeItem(at: root) }
        let workspaces = root.appendingPathComponent("SigningWorkspaces", isDirectory: true)
        let orphan = workspaces.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let unrelated = workspaces.appendingPathComponent("unrelated", isDirectory: true)
        try files.createDirectory(at: orphan, withIntermediateDirectories: true)
        try files.createDirectory(at: unrelated, withIntermediateDirectories: false)

        let bootstrapper = AppBootstrapper(root: root, probeKeychain: { errSecItemNotFound })
        try await bootstrapper.prepare()
        XCTAssertFalse(files.fileExists(atPath: orphan.path))
        XCTAssertTrue(files.fileExists(atPath: unrelated.path))
        XCTAssertTrue(files.fileExists(atPath: root.appendingPathComponent("Packages").path))

        try files.createDirectory(at: orphan, withIntermediateDirectories: false)
        try await bootstrapper.prepare()
        XCTAssertTrue(files.fileExists(atPath: orphan.path))
    }

    func testBootstrapReportsUnavailableKeychainWithoutExposingStatus() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let bootstrapper = AppBootstrapper(root: root, probeKeychain: { errSecInteractionNotAllowed })
        do {
            try await bootstrapper.prepare()
            XCTFail("A locked Keychain must not be reported as ready.")
        } catch let error as VexSignError {
            XCTAssertEqual(error, .keychainAccessDenied)
        }
    }

    private func makeProfile(pattern: String, wildcard: Bool) -> ProvisioningProfile {
        ProvisioningProfile(
            id: UUID(), name: "Synthetic development profile", teamID: "FIXTURE", appIDPrefix: "FIXTURE",
            bundleIdentifierPattern: pattern, isWildcard: wildcard, provisionedDeviceUDIDs: ["fixture-device"],
            entitlements: [:], expiresAt: referenceDate.addingTimeInterval(3600)
        )
    }
}
