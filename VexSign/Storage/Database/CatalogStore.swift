//  CatalogStore.swift
//  VexSign

import CryptoKit
import Foundation

actor CatalogStore {
    private let database: EcosystemDatabase

    init(database: EcosystemDatabase = .shared) {
        self.database = database
    }

    func feed(for source: URL) async throws -> RepositoryFeed? {
        let cached = try await database.read(Self.key(for: source), as: RepositoryFeed.self)
        return cached?.sourceURL == source ? cached : nil
    }

    func save(_ feed: RepositoryFeed) async throws {
        try await database.write(feed, key: Self.key(for: feed.sourceURL))
    }

    private static func key(for url: URL) -> String {
        "catalog-feed:" + SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
