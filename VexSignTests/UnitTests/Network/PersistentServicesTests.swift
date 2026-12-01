//  PersistentServicesTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

final class PersistentServicesTests: XCTestCase {
    func testResumeRecordRestoresOnlyForMatchingPolicy() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) } // try? ok: isolated test cleanup
        let source = try XCTUnwrap(URL(string: "https://example.com/package.ipa"))
        let digest = String(repeating: "e", count: 64)
        let record = TransferResumeStore.Record(source: source, digest: digest, wifiOnly: true, resumeData: Data([1, 2, 3]))
        try await TransferResumeStore(root: root).save(record)
        let reopened = TransferResumeStore(root: root)
        let matching = try await reopened.load(.init(source: source, digest: digest, wifiOnly: true, resumeData: nil))
        let differentPolicy = try await reopened.load(.init(source: source, digest: digest, wifiOnly: false, resumeData: nil))
        XCTAssertEqual(matching, record)
        XCTAssertNil(differentPolicy)
    }

    func testConditionalSyncAndCatalogDeduplication() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) } // try? ok: isolated test cleanup
        let first = try XCTUnwrap(URL(string: "https://example.com/one.json"))
        let second = try XCTUnwrap(URL(string: "https://example.com/two.json"))
        let database = EcosystemDatabase(root: root)
        let coordinator = RepositorySyncCoordinator(store: CatalogStore(database: database)) { request in
            if request.value(forHTTPHeaderField: "If-None-Match") == "\"catalog\"",
               request.value(forHTTPHeaderField: "If-Modified-Since") == "Wed, 01 Jan 2025 00:00:00 GMT" {
                return .init(status: 304, bytes: Data(), eTag: nil, lastModified: nil)
            }
            let fixture = """
            {"name":"Example","apps":[{"name":"Sample","bundleIdentifier":"com.example.sample","version":"2.0","downloadURL":"https://example.com/sample.ipa"}]}
            """
            return .init(status: 200, bytes: Data(fixture.utf8), eTag: "\"catalog\"", lastModified: "Wed, 01 Jan 2025 00:00:00 GMT")
        }
        _ = try await coordinator.sync(sourceURL: first, cached: nil)
        _ = try await coordinator.sync(sourceURL: second, cached: nil)
        let result = try await coordinator.sync(sourceURL: first, cached: nil)
        XCTAssertEqual(result, .unchanged)
        let catalog = try await coordinator.offlineCatalog(sources: [first, second])
        XCTAssertEqual(catalog.count, 1)
        XCTAssertEqual(catalog.first?.sourceFeedIDs, Set([first, second]))
        XCTAssertEqual(catalog.first?.versionHistory.count, 2)
    }

    func testBackupRoundTripAndWrongPassphrase() async throws {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("vexbackup")
        defer { try? FileManager.default.removeItem(at: destination) } // try? ok: isolated test cleanup
        let source = try XCTUnwrap(URL(string: "https://example.com/repository.json"))
        let contents = EncryptedBackupService.Contents(repositorySources: [source], signingPresets: [], apps: [])
        let service = EncryptedBackupService()
        let passphrase = "synthetic backup passphrase"
        try await service.export(contents, to: destination, passphrase: passphrase)
        let restored = try await service.reviewRestore(from: destination, passphrase: passphrase, confirmation: passphrase)
        XCTAssertEqual(restored, contents)
        do {
            _ = try await service.reviewRestore(from: destination, passphrase: "incorrect passphrase", confirmation: "incorrect passphrase")
            XCTFail("An incorrect passphrase must not decrypt the backup")
        } catch is BackupCrypto.Failure {
            // Authentication denied the restore.
        }
    }

    func testDiagnosticExportMarker() {
        let text = DiagnosticRedactor.redact("password=synthetic-secret")
        XCTAssertTrue(text.contains("***REDACTED***"))
        XCTAssertFalse(text.contains("synthetic-secret"))
    }
}
