//  VerifiedFeaturePortsTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

final class VerifiedFeaturePortsTests: XCTestCase {
    @MainActor
    private final class BackupStub: EncryptedBackupProviding {
        var requests = 0

        func exportMetadata(passphrase: String) async throws -> URL {
            requests += 1
            return URL.temporaryDirectory.appendingPathComponent("synthetic.vexbackup")
        }

        func reviewMetadata(at url: URL, passphrase: String, confirmation: String) async throws -> EncryptedBackupContents {
            requests += 1
            return .init(repositorySources: [], signingPresets: [], apps: [])
        }
    }

    @MainActor
    func testBackupModelDoesNotCallPortWithUnconfirmedPassword() async throws {
        let provider = BackupStub()
        let model = EncryptedBackupViewModel(provider: provider)
        let url = URL.temporaryDirectory.appendingPathComponent("synthetic.vexbackup")
        do {
            _ = try await model.run(url: url, password: "sample phrase", confirmation: "different phrase")
            XCTFail("A different confirmation must be rejected")
        } catch is VexSignError {
            XCTAssertEqual(provider.requests, 0)
            XCTAssertNil(model.preview)
        }
        _ = try await model.run(url: url, password: "sample phrase", confirmation: "sample phrase")
        XCTAssertEqual(provider.requests, 1)
        XCTAssertNotNil(model.preview)
    }

    func testPersistedTransferEntriesDistinguishResumeAndRestart() async throws {
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) } // try? ok: test cleanup
        let source = try XCTUnwrap(URL(string: "https://example.com/synthetic.ipa"))
        let digest = String(repeating: "e", count: 64)
        let writer = TransferResumeStore(root: directory)
        try await writer.save(.init(source: source, digest: digest, wifiOnly: true, resumeData: Data([1])))
        try await writer.save(.init(source: source, digest: digest, wifiOnly: false, resumeData: nil))
        let coordinator = ResumableDownloadCoordinator(resumeStore: TransferResumeStore(root: directory))
        let entries = try await coordinator.restoredTransfers()
        XCTAssertEqual(entries.first(where: { $0.wifiOnly })?.state, .resumeAvailable)
        XCTAssertEqual(entries.first(where: { !$0.wifiOnly })?.state, .restartRequired)
    }
}
