//  CatalogApp.swift
//  VexSign

import Foundation

struct CatalogApp: Sendable, Codable, Identifiable, Hashable {
    struct Release: Sendable, Codable, Identifiable, Hashable {
        struct ID: Sendable, Hashable {
            let sourceFeedID: URL
            let version: String
            let buildNumber: String?
            let downloadURL: URL
        }

        var id: ID {
            ID(sourceFeedID: sourceFeedID, version: version, buildNumber: buildNumber, downloadURL: downloadURL)
        }

        let version: String
        let buildNumber: String?
        let publishedAt: Date?
        let sourceFeedID: URL
        let downloadURL: URL
        let sha256: String?
    }

    var id: String { bundleIdentifier }

    let bundleIdentifier: String
    let displayName: String
    let sourceFeedIDs: Set<URL>
    let versionHistory: [Release]
}
