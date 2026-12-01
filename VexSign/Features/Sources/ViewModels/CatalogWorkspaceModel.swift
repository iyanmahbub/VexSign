//  CatalogWorkspaceModel.swift
//  VexSign

import Foundation
import Observation
import NimbleExtensions

@MainActor
@Observable
final class CatalogWorkspaceModel {
    private(set) var sources: [CatalogSourceRecord] = []
    private(set) var snapshots: [String: CatalogSnapshot] = [:]
    private(set) var hits: [CatalogSearchHit] = []
    private(set) var updates: [CatalogUpdateCandidate] = []
    private(set) var isBusy = false
    var query = CatalogSearchQuery()
    var message: String?

    private let provider: any CatalogWorkspaceProviding

    init(provider: any CatalogWorkspaceProviding) { self.provider = provider }

    func load() async { await perform {} }

    func addSource(address: String, format: CatalogSourceFormat) async {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        await perform { message = try await provider.addSource(address: address, format: format) }
    }

    func removeSource(_ source: CatalogSourceRecord) async {
        await perform { try await provider.removeSource(source) }
    }

    func updateMetadata(_ source: CatalogSourceRecord, name: String, summary: String?, artworkURL: String?, format: CatalogSourceFormat) async {
        await perform {
            try await provider.updateMetadata(source, name: name, summary: summary, artworkURL: artworkURL, format: format)
            message = .localized("Source metadata saved.")
        }
    }

    func setEnabled(_ source: CatalogSourceRecord, enabled: Bool) async {
        await perform { try await provider.setEnabled(source, enabled: enabled) }
    }

    func refreshAll() async { await perform { await provider.refreshAll() } }

    func refresh(_ source: CatalogSourceRecord) async { await perform { try await provider.refresh(source) } }

    func search() {
        hits = provider.search(snapshots: snapshots.sorted { $0.key < $1.key }.map(\.value), query: query, limit: 250)
    }

    func download(_ app: CatalogAppRecord, release: CatalogRelease? = nil) {
        let verified = sources.first { $0.id == app.sourceID }?.integrityVerified ?? false
        do { message = try provider.download(app, release: release, integrityVerified: verified) }
        catch { message = error.localizedDescription }
    }

    func updateDownload(_ candidate: CatalogUpdateCandidate) { download(candidate.app, release: candidate.release) }

    private func perform(_ action: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try Task.checkCancellation()
            try await action()
            let result = try await provider.load()
            try Task.checkCancellation()
            sources = result.sources
            snapshots = result.snapshots
            search()
            updates = provider.updates(snapshots: Array(snapshots.values))
        } catch is CancellationError {
            return
        } catch { message = error.localizedDescription }
    }
}
