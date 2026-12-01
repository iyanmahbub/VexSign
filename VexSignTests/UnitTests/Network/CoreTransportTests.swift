//  CoreTransportTests.swift
//  VexSign

import Foundation
import NativeSigning
import XCTest
@testable import VexSign

final class CoreTransportTests: XCTestCase {
    func testRangeNormalizationAndRejection() {
        XCTAssertEqual(OTAByteRange.parse("bytes=4-8", size: 20)?.bytes, 4..<9)
        XCTAssertEqual(OTAByteRange.parse("bytes=4-", size: 20)?.header, "bytes=4-19")
        XCTAssertEqual(OTAByteRange.parse("bytes=-5", size: 20)?.bytes, 15..<20)
        XCTAssertEqual(OTAByteRange.parse("bytes=-30", size: 20)?.bytes, 0..<20)
        XCTAssertEqual(OTAByteRange.parse("bytes=18-44", size: 20)?.bytes, 18..<20)
        for invalid in ["bytes=0-1,3-4", "bytes=20-", "bytes=5-4", "bytes=+1-3", "bytes=-0", "bytes=0-9223372036854775808"] {
            XCTAssertNil(OTAByteRange.parse(invalid, size: 20), invalid)
        }
    }

    func testManifestIncludesOnlyTheLoopbackPackage() throws {
        let url = try XCTUnwrap(URL(string: "https://127.0.0.1:52100/example/payload.ipa"))
        let package = AppPackage(
            id: UUID(), bundleIdentifier: "com.example.fixture", displayName: "Fixture & Sample", version: "1.2",
            buildNumber: "7", minimumOSVersion: nil, architectures: ["arm64"], entitlements: [:],
            fileSizeBytes: 256, sha256: String(repeating: "ab", count: 32),
            archiveURL: URL(fileURLWithPath: "/tmp/fixture.ipa"), expirationDate: nil, lifecycleState: .signed
        )
        let manifest = try LoopbackOTAServer.manifest(for: package, payloadURL: url)
        let root = try XCTUnwrap(PropertyListSerialization.propertyList(from: manifest, format: nil) as? [String: Any])
        let item = try XCTUnwrap((root["items"] as? [[String: Any]])?.first)
        let metadata = try XCTUnwrap(item["metadata"] as? [String: String])
        let assets = try XCTUnwrap(item["assets"] as? [[String: String]])
        XCTAssertEqual(metadata["title"], "Fixture & Sample")
        XCTAssertEqual(metadata["bundle-identifier"], package.bundleIdentifier)
        XCTAssertEqual(metadata["bundle-version"], package.version)
        XCTAssertEqual(assets, [["kind": "software-package", "url": url.absoluteString]])
        let remote = try XCTUnwrap(URL(string: "https://example.invalid/payload.ipa"))
        XCTAssertThrowsError(try LoopbackOTAServer.manifest(for: package, payloadURL: remote))
    }

    func testClientInfoRequiresBothUnmodifiedProviderValues() throws {
        let identity = try AnisetteClientIdentity(document: Data(#"{"client_info":"Fixture client","user_agent":"Fixture/1"}"#.utf8))
        XCTAssertTrue(identity.matches(clientInfo: "Fixture client", userAgent: "Fixture/1"))
        XCTAssertFalse(identity.matches(clientInfo: "Fixture client", userAgent: "Fixture/2"))
        XCTAssertFalse(identity.matches(clientInfo: "fixture client", userAgent: "Fixture/1"))
        XCTAssertThrowsError(try AnisetteClientIdentity(document: Data(#"{"client_info":"Fixture client"}"#.utf8)))
        XCTAssertThrowsError(try AnisetteClientIdentity(document: Data(#"{"client_info":"One","client_info":"Two","user_agent":"Fixture/1"}"#.utf8)))
    }

    func testDeliveryCannotSkipManifestOrProveInstallation() {
        let starting = InstallationCoordinator.State.preparing
        XCTAssertEqual(starting.receiving(.transferring), .preparing)
        XCTAssertEqual(starting.receiving(.delivered), .preparing)
        let manifest = starting.receiving(.manifest)
        XCTAssertEqual(manifest, .servingManifest)
        let transferring = manifest.receiving(.transferring)
        XCTAssertEqual(transferring, .transferring)
        let handedOff = transferring.receiving(.delivered)
        XCTAssertEqual(handedOff, .handedOffToSystem)
        XCTAssertEqual(handedOff.receiving(.manifest), .handedOffToSystem)
    }
}
