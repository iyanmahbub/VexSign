//  CatalogWorkspaceAdapter.swift
//  VexSign

import Foundation
import UIKit
import NimbleExtensions

@MainActor
struct CatalogWorkspaceAdapter: CatalogWorkspaceProviding {
    private let container: AppContainer
    private let registry: CatalogSourceRegistry
    private let persistence: CatalogPersistence
    private let refresh: CatalogRefreshService

    init(
        container: AppContainer,
        registry: CatalogSourceRegistry? = nil,
        persistence: CatalogPersistence = CatalogPersistence(),
        refresh: CatalogRefreshService? = nil
    ) {
        self.container = container
        self.persistence = persistence
        let registry = registry ?? CatalogSourceRegistry(persistence: persistence)
        self.registry = registry
        self.refresh = refresh ?? CatalogRefreshService(fetcher: CatalogRefreshService.liveFetcher(),
                                                        registry: registry, persistence: persistence)
    }

    func load() async throws -> (sources: [CatalogSourceRecord], snapshots: [String: CatalogSnapshot]) {
        let sources = try await registry.reconcile(configured: container.workspace.snapshot.repositories)
        let snapshots = try await persistence.allSnapshots(sourceIDs: sources.map(\.id))
        return (sources, snapshots)
    }

    func addSource(address: String, format: CatalogSourceFormat) async throws -> String {
        let preview = try await refresh.preview(address: address, format: format)
        let url = try container.repositoryTransportPreferences.normalizedRepositoryURL(address)
        let added: Result<String, Error> = await withCheckedContinuation { continuation in
            container.repositories.add(address: url.absoluteString) { continuation.resume(returning: $0) }
        }
        _ = try added.get()
        let source: CatalogSourceRecord
        do {
            source = try await registry.add(url: url, name: preview.name ?? url.host ?? address,
                                            format: format, declaredIdentifier: preview.sourceID)
        } catch CatalogSourceError.duplicateSource {
            return .localized("This repository is already configured.")
        }
        _ = try await registry.recordRefresh(id: source.id, outcome: .verified(preview, integrityVerified: false),
                                             duration: 0, statusCode: nil)
        return String.localized("Added %@ with %lld validated applications.", arguments: preview.name ?? address, preview.apps.count)
    }

    func removeSource(_ source: CatalogSourceRecord) async throws {
        guard let record = container.workspace.snapshot.repositories.first(where: {
            CatalogSourceRegistry.id(for: $0) == source.id
        }) else { return }
        try container.repositories.remove([record], offeringUndo: false)
        try await registry.remove(id: source.id)
    }

    func updateMetadata(_ source: CatalogSourceRecord, name: String, summary: String?, artworkURL: String?, format: CatalogSourceFormat) async throws {
        _ = try await registry.update(id: source.id, name: name, summary: summary,
                                      artworkURL: artworkURL?.trimmingCharacters(in: .whitespacesAndNewlines), format: format)
    }

    func setEnabled(_ source: CatalogSourceRecord, enabled: Bool) async throws {
        _ = try await registry.setEnabled(id: source.id, enabled: enabled)
        SourcePreferences.setEnabled(enabled, for: source.id)
    }

    func refreshAll() async {
        let configured = container.workspace.snapshot.repositories
        await container.sources.fetchSources(configured, refresh: true)
        _ = await refresh.refreshAll()
    }

    func refresh(_ source: CatalogSourceRecord) async throws {
        let configured = container.workspace.snapshot.repositories.filter { CatalogSourceRegistry.id(for: $0) == source.id }
        await container.sources.fetchSources(configured, refresh: true, configuredSources: configured)
        _ = try await refresh.refresh(sourceID: source.id)
    }

    func search(snapshots: [CatalogSnapshot], query: CatalogSearchQuery, limit: Int) -> [CatalogSearchHit] {
        Array(CatalogSearch.search(snapshots: snapshots, query: query).prefix(limit))
    }

    func download(_ app: CatalogAppRecord, release: CatalogRelease?, integrityVerified: Bool) throws -> String {
        let request = try CatalogDownloadResolver.resolve(
            app: app, release: release, integrityVerified: integrityVerified
        )
        let expectation = DownloadIntegrity.Expectation(
            byteCount: request.expectation.byteCount, sha256: request.expectation.sha256
        )
        let download = DownloadManager.shared.startDownload(
            from: request.url,
            id: app.id,
            appName: request.appName,
            appDescription: request.appDescription,
            originURL: URL(string: app.sourceURL),
            integrity: expectation.isEmpty ? nil : expectation
        )
        // A refused request returns an untracked placeholder with the same URL.
        // Never claim the transfer started until the manager registered it.
        if DownloadManager.shared.isTracked(download) {
            return String.localized("Downloading %@ %@ from %@.", arguments: app.name, request.version, app.sourceName)
        } else {
            return .localized("The download manager refused this release. Check the release URL and your download settings, then retry.")
        }
    }

    func updates(snapshots: [CatalogSnapshot]) -> [CatalogUpdateCandidate] {
        let installed = container.workspace.snapshot.apps.map {
            CatalogInstalledApp(
                name: $0.name ?? "",
                bundleIdentifier: $0.identifier ?? $0.originalIdentifier ?? "",
                version: $0.version,
                sourceURL: $0.source?.absoluteString,
                recordID: $0.recordID
            )
        }
        let hasIdentity = SigningIdentityAvailability.hasUsableIdentity(
            in: container.workspace.snapshot.certificates
        )
        return CatalogUpdateDetector.detect(
            installed: installed,
            apps: snapshots.flatMap(\.apps),
            currentOSVersion: UIDevice.current.systemVersion,
            signingIdentityAvailable: hasIdentity
        )
    }
}
