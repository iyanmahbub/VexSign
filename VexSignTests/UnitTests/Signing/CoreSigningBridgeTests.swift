//  CoreSigningBridgeTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

final class CoreSigningBridgeTests: XCTestCase {
    func testPlistRewritesOnlyRequestedValues() throws {
        let policy = SigningBundlePolicy(configuration: configuration())
        let original: [String: Any] = ["CFBundleIdentifier": "com.example.original", "CFBundleVersion": "17"]
        let identifier = policy.identifier(for: "com.example.original")
        let result = try policy.rewrite(original, identifier: identifier)
        XCTAssertEqual(identifier, "com.example.custom")
        XCTAssertEqual(result["CFBundleIdentifier"] as? String, identifier)
        XCTAssertEqual(result["CFBundleDisplayName"] as? String, "Example")
        XCTAssertEqual(result["CFBundleVersion"] as? String, "17")
        XCTAssertEqual(result["MinimumOSVersion"] as? String, "17.2")
        XCTAssertEqual(result["UIFileSharingEnabled"] as? Bool, true)
        XCTAssertEqual(result["LSSupportsOpeningDocumentsInPlace"] as? Bool, true)
        XCTAssertEqual(original["CFBundleIdentifier"] as? String, "com.example.original")
    }

    func testRandomizedNamespaceIsStableForSavedConfiguration() {
        let configuration = configuration(randomized: true)
        let policy = SigningBundlePolicy(configuration: configuration)
        let identifier = policy.identifier(for: "com.example.original")
        XCTAssertTrue(identifier.hasPrefix("com.example.custom.p"))
        XCTAssertEqual(SigningBundlePolicy(configuration: configuration).identifier(for: "com.example.original"), identifier)
    }

    func testCloudPlaceholdersAreRemovedButConcreteContainersAreRetained() {
        let policy = SigningBundlePolicy(configuration: configuration())
        let containers = "com.apple.developer.icloud-container-identifiers"
        let store = "com.apple.developer.ubiquity-kvstore-identifier"
        let groups = "com.apple.security.application-groups"
        let profile = ProvisioningProfile(
            id: UUID(), name: "Fixture", teamID: "FIXTURE", appIDPrefix: "FIXTURE",
            bundleIdentifierPattern: "com.example.*", isWildcard: true, provisionedDeviceUDIDs: [],
            entitlements: [groups: .array([.string("group.example.allowed")])], expiresAt: .distantFuture
        )
        let values = policy.sanitizeEntitlements([
            containers: ["iCloud.*", "$(AppIdentifierPrefix)placeholder", "iCloud.com.example"],
            store: "$(TeamIdentifierPrefix)com.example",
            groups: ["group.example.allowed", "group.example.unsupported"]
        ], profile: profile)
        XCTAssertEqual(values[containers] as? [String], ["iCloud.com.example"])
        XCTAssertNil(values[store])
        XCTAssertEqual(values[groups] as? [String], ["group.example.allowed"])
    }

    func testLegacyLoadCommandIsRewrittenWithoutMovingSections() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let legacy = "@rpath/CydiaSubstrate.framework/CydiaSubstrate"
        let original = InjectionFixtures.machO(loadPaths: [legacy], includeCodeSignature: false)
        try original.write(to: file)
        try HookRuntimeRewriter.rewrite(file, thin: false)
        let replacement = try Data(contentsOf: file)
        XCTAssertEqual(replacement.count, original.count)
        let loads = MachOInspector.inspect(replacement).resolvedLinkedLibraries
        XCTAssertEqual(loads, ["@executable_path/Frameworks/ElleKit.framework/ElleKit"])
        XCTAssertEqual(replacement.suffix(from: 1_024), original.suffix(from: 1_024))
    }

    func testQueueReportsTransitionsAndDoesNotContinueAfterFailure() async throws {
        let queue = SigningQueueCoordinator(thermalState: { .nominal })
        let idle = await queue.state
        XCTAssertEqual(idle, .idle)
        let completed = try await queue.run(preflight: {
            let state = await queue.state
            XCTAssertEqual(state, .preflighting)
        }, clone: {
            let state = await queue.state
            XCTAssertEqual(state, .cloning)
            return 7
        }, patch: { value in
            let state = await queue.state
            XCTAssertEqual(state, .patching)
            XCTAssertEqual(value, 7)
            return value
        }, sign: { value in
            let state = await queue.state
            XCTAssertEqual(state, .signing)
            return value + 1
        })
        XCTAssertEqual(completed, 8)
        let finished = await queue.state
        XCTAssertEqual(finished, .completed)

        do {
            try await queue.run(preflight: { throw VexSignError.certificateExpired }, clone: {
                XCTFail("A failed request must not clone.")
            }, patch: { _ in
                XCTFail("A failed request must not patch.")
            }, sign: { _ in
                XCTFail("A failed request must not sign.")
            })
            XCTFail("Expected the preflight error.")
        } catch let error as VexSignError {
            XCTAssertEqual(error, .certificateExpired)
        }
        let failed = await queue.state
        XCTAssertEqual(failed, .failed)
    }

    private func configuration(randomized: Bool = false) -> SigningConfiguration {
        SigningConfiguration(
            id: UUID(), customBundleIdentifier: "com.example.custom", customDisplayName: "Example",
            stripAppExtensions: false, stripWatchApplication: false, stripUnsupportedAppGroups: true,
            enableFileSharing: true, enablePPQProtection: randomized, minimumOSVersionOverride: "17.2", injectedTweaks: []
        )
    }
}
