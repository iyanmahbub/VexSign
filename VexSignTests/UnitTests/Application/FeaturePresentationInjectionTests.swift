//  FeaturePresentationInjectionTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

final class FeaturePresentationInjectionTests: XCTestCase {
    @MainActor
    private final class RulesStub: UpdateRulesProviding {
        var saved = PerAppUpdateRule()
        var lastID: String?

        func rule(forBundleID bundleID: String?) -> PerAppUpdateRule { saved }
        func setRule(_ rule: PerAppUpdateRule, forBundleID bundleID: String?) {
            saved = rule
            lastID = bundleID
        }
        func removeRule(forBundleID bundleID: String?) { saved = .init() }
    }

    @MainActor
    private final class ProviderStub: AnisetteConfigurationProviding {
        var currentConfiguration: AnisetteConfiguration?
        func loadBundledCatalog() throws -> AnisetteServerCatalog { throw VexSignError.invalidInput("No test catalogue") }
        func probe(_ configuration: AnisetteConfiguration) async throws {}
        func save(_ configuration: AnisetteConfiguration) throws { currentConfiguration = configuration }
        func clear() { currentConfiguration = nil }
        func synchronize() async {}
    }

    @MainActor
    private final class TaskStub: TaskWorkspaceProviding {
        var warning: String? = "Synthetic warning"
        func state() -> TaskWorkspaceState { .init(recoveryWarning: warning) }
        func changes() -> AsyncStream<TaskWorkspaceState> { AsyncStream { $0.finish() } }
        func iconData(taskID: String) -> Data? { nil }
        func retry(taskID: String, allowingUnconfirmedInstall: Bool) -> Bool { false }
        func removeHistory(taskID: String) -> Bool { false }
        func restoreHistory(taskID: String) -> Bool { false }
        func clearHistory() { warning = nil }
        func reverifyDownload(id: UUID) {}
        func retryDownload(id: UUID) {}
        func forgetDownload(id: UUID) {}
    }

    @MainActor
    private final class CompanionStub: CompanionArchivePreparing {
        var staged: URL?
        func prepareLibrary(_ app: LibraryAppReference, progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
            throw VexSignError.invalidInput("No test library")
        }
        func stage(_ source: URL) async throws -> URL { staged = source; return source }
        func prepareEmbeddedImport(_ stagedURL: URL) async throws -> Bool { false }
        func share(_ stagedURL: URL) throws {}
        func remove(_ stagedURL: URL) throws {}
    }

    @MainActor
    private final class ArchiveCatalogStub: ArchiveWorkspaceCatalogProviding {
        var discarded = false
        func open(ipa url: URL) async throws -> ArchiveWorkspaceProviding { throw VexSignError.corruptedArchive }
        func open(recent record: IPAWorkspaceRecord) throws -> ArchiveWorkspaceProviding { throw VexSignError.corruptedArchive }
        func open(app: LibraryAppReference) throws -> ArchiveWorkspaceProviding { throw VexSignError.corruptedArchive }
        func recents() -> [IPAWorkspaceRecord] { [] }
        func discardAll() throws { discarded = true }
    }

    @MainActor
    func testCompanionModelStagesThroughInjectedPort() async throws {
        let provider = CompanionStub()
        let model = CompanionArchiveModel(useCase: CompanionArchiveUseCase(provider: provider))
        let url = URL.temporaryDirectory.appendingPathComponent("synthetic.ipa")
        let staged = try await model.stage(url)
        XCTAssertEqual(staged, url)
        XCTAssertEqual(provider.staged, url)
    }

    @MainActor
    func testArchiveCatalogModelDiscardsThroughInjectedPort() throws {
        let provider = ArchiveCatalogStub()
        let model = ArchiveCatalogModel(useCase: ArchiveWorkspaceCatalogUseCase(provider: provider))
        XCTAssertTrue(model.recents().isEmpty)
        try model.discardAll()
        XCTAssertTrue(provider.discarded)
    }

    @MainActor
    func testUpdateEditorPersistsRulesThroughInjectedPort() {
        let provider = RulesStub()
        let model = UpdateRulesViewModel(bundleID: "com.example.sample", provider: provider)
        model.rule.disableUpdates = true
        model.rule.ignoredVersion = "2.0"
        model.rule.pinnedCertificateUUID = "synthetic-certificate"
        model.save()
        XCTAssertEqual(provider.lastID, "com.example.sample")
        XCTAssertEqual(provider.saved, model.rule)
    }

    @MainActor
    func testAnisetteModelReloadsInjectedDescriptor() throws {
        let provider = ProviderStub()
        let model = AnisetteSettingsViewModel(useCase: AnisetteProviderUseCase(provider: provider))
        XCTAssertFalse(model.isConfigured)
        try provider.save(.init(identifier: "sample", displayName: "Example", policyRevision: "1", endpoint: nil, protocolKind: .v3))
        model.reload()
        XCTAssertEqual(model.currentDescriptor?.protocolKind, .v3)
    }

    @MainActor
    func testTaskModelRefreshesFromInjectedPortAfterMutation() {
        let model = TaskWorkspaceModel(useCase: TaskWorkspaceUseCase(provider: TaskStub()))
        XCTAssertNotNil(model.recoveryWarning)
        model.clearHistory()
        XCTAssertNil(model.recoveryWarning)
    }
}
