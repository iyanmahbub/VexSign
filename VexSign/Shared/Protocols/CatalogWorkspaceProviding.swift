//  CatalogWorkspaceProviding.swift
//  VexSign

import Foundation

@MainActor
protocol CatalogWorkspaceProviding {
    func load() async throws -> (sources: [CatalogSourceRecord], snapshots: [String: CatalogSnapshot])
    func addSource(address: String, format: CatalogSourceFormat) async throws -> String
    func removeSource(_ source: CatalogSourceRecord) async throws
    func updateMetadata(_ source: CatalogSourceRecord, name: String, summary: String?, artworkURL: String?, format: CatalogSourceFormat) async throws
    func setEnabled(_ source: CatalogSourceRecord, enabled: Bool) async throws
    func refreshAll() async
    func refresh(_ source: CatalogSourceRecord) async throws
    func search(snapshots: [CatalogSnapshot], query: CatalogSearchQuery, limit: Int) -> [CatalogSearchHit]
    func updates(snapshots: [CatalogSnapshot]) -> [CatalogUpdateCandidate]
    func download(_ app: CatalogAppRecord, release: CatalogRelease?, integrityVerified: Bool) throws -> String
}
