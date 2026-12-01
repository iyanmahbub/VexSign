//  RepositoryFeed.swift
//  VexSign

import Foundation

struct RepositoryFeed: Sendable, Codable, Identifiable, Hashable {
    var id: URL { sourceURL }

    let sourceURL: URL
    let name: String
    let apps: [CatalogApp]
    let eTag: String?
    let lastModified: String?
}
