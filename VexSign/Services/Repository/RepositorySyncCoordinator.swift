//  RepositorySyncCoordinator.swift
//  VexSign

import Foundation

actor RepositorySyncCoordinator: RepositorySyncPort {
    struct Response: Sendable {
        let status: Int
        let bytes: Data
        let eTag: String?
        let lastModified: String?
    }

    struct Selection: Equatable, Sendable {
        let release: CatalogApp.Release
        let pinnedCertificateUUID: String?
    }

    private let store: CatalogStore
    private let fetch: @Sendable (URLRequest) async throws -> Response
    private var pending: Set<URL> = []

    init(store: CatalogStore = CatalogStore(), fetch: @escaping @Sendable (URLRequest) async throws -> Response = RepositorySyncCoordinator.fetchResponse) {
        self.store = store
        self.fetch = fetch
    }

    func sync(sourceURL: URL, cached: RepositoryFeed?) async throws -> RepositorySyncResult {
        try SourceURLPolicy.validate(sourceURL)
        guard sourceURL.query == nil, sourceURL.fragment == nil else {
            throw VexSignError.invalidInput("Use a repository URL without embedded credentials or query parameters.")
        }
        guard pending.count < 8, pending.insert(sourceURL).inserted else {
            throw VexSignError.source("A repository refresh is already active or the refresh limit was reached.")
        }
        defer { pending.remove(sourceURL) }
        let persisted = try await store.feed(for: sourceURL)
        let previous = persisted ?? (cached?.sourceURL == sourceURL ? cached : nil)
        let apiURL = GitHubReleaseSource.apiURL(for: sourceURL)
        var request = URLRequest(url: apiURL ?? sourceURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue(Self.validator(previous?.eTag), forHTTPHeaderField: "If-None-Match")
        request.setValue(Self.validator(previous?.lastModified), forHTTPHeaderField: "If-Modified-Since")
        let response = try await fetch(request)
        try Task.checkCancellation()
        if response.status == 304, let previous,
           request.value(forHTTPHeaderField: "If-None-Match") != nil || request.value(forHTTPHeaderField: "If-Modified-Since") != nil {
            if persisted == nil { try await store.save(previous) }
            return .unchanged
        }
        guard response.status == 200 else { throw VexSignError.source("The repository did not return a valid response.") }
        let payload = apiURL == nil ? response.bytes : try GitHubReleaseSource.feedPayload(from: response.bytes, sourceURL: sourceURL)
        let document = try RepositoryImporter.decode(payload)
        let apps = try Self.apps(in: document, source: sourceURL)
        let feed = RepositoryFeed(sourceURL: sourceURL, name: document.name, apps: apps,
                                  eTag: Self.validator(response.eTag), lastModified: Self.validator(response.lastModified))
        try Task.checkCancellation()
        try await store.save(feed)
        return .updated(feed)
    }

    func offlineCatalog(sources: [URL]) async throws -> [CatalogApp] {
        guard sources.count <= 64 else { throw VexSignError.archiveSizeLimitExceeded }
        var feeds: [RepositoryFeed] = []
        var count = 0
        for source in Set(sources) {
            try Task.checkCancellation()
            if let feed = try await store.feed(for: source) {
                count += feed.apps.count
                guard count <= 25_000 else { throw VexSignError.archiveSizeLimitExceeded }
                feeds.append(feed)
            }
        }
        return Self.merge(feeds)
    }

    static func merge(_ feeds: [RepositoryFeed]) -> [CatalogApp] {
        let grouped = Dictionary(grouping: feeds.sorted { $0.sourceURL.absoluteString < $1.sourceURL.absoluteString }
            .flatMap(\.apps), by: \.bundleIdentifier)
        return grouped.keys.sorted().compactMap { identifier in
            guard let group = grouped[identifier], let first = group.first else { return nil }
            var seen: Set<CatalogApp.Release.ID> = []
            let releases = group.flatMap(\.versionHistory).filter { seen.insert($0.id).inserted }
            return CatalogApp(bundleIdentifier: identifier, displayName: first.displayName,
                              sourceFeedIDs: Set(group.flatMap(\.sourceFeedIDs)), versionHistory: releases)
        }
    }

    static func selectUpdate(for app: CatalogApp, installedVersion: String, rule: PerAppUpdateRule) -> Selection? {
        guard !rule.disableUpdates else { return nil }
        let candidates = app.versionHistory.filter { release in
            VersionOrder.isNewer(release.version, than: installedVersion)
                && !(rule.ignoredVersion.map { VersionOrder.isSame($0, release.version) } ?? false)
                && release.sourceFeedID.absoluteString != rule.ignoredSourceID
        }
        let selected = candidates.sorted { lhs, rhs in
            let left = lhs.sourceFeedID.absoluteString
            let right = rhs.sourceFeedID.absoluteString
            if (left == rule.preferredSourceID) != (right == rule.preferredSourceID) { return left == rule.preferredSourceID }
            if let order = VersionOrder.precedence(lhs.version, rhs.version), order != .orderedSame {
                return order == .orderedDescending
            }
            if left != right { return left < right }
            return lhs.downloadURL.absoluteString < rhs.downloadURL.absoluteString
        }.first
        return selected.map { Selection(release: $0, pinnedCertificateUUID: rule.pinnedCertificateUUID) }
    }

    private static func apps(in document: RepositoryDocument, source: URL) throws -> [CatalogApp] {
        guard document.apps.count <= 5_000 else { throw VexSignError.archiveSizeLimitExceeded }
        let dates = ISO8601DateFormatter()
        return try document.apps.map { row in
            try Task.checkCancellation()
            guard !row.name.isEmpty, row.name.utf8.count <= 512, !row.bundleIdentifier.isEmpty,
                  row.bundleIdentifier.utf8.count <= 255 else { throw VexSignError.corruptedArchive }
            func release(version: String, build: String?, date: String?, url raw: String?, hash: String?) throws -> CatalogApp.Release {
                guard !version.isEmpty, version.utf8.count <= 128, let raw,
                      raw.utf8.count <= 4096, let url = URL(string: raw) else { throw VexSignError.corruptedArchive }
                try SourceURLPolicy.validate(url)
                return CatalogApp.Release(version: version, buildNumber: build, publishedAt: date.flatMap(dates.date(from:)),
                                          sourceFeedID: source, downloadURL: url, sha256: hash)
            }
            func text(_ value: RepositoryJSON?) -> String? {
                if case .string(let string)? = value { return string }
                return nil
            }
            let history: [CatalogApp.Release]
            if case .array(let versions)? = row.extra["versions"], !versions.isEmpty {
                guard versions.count <= 64 else { throw VexSignError.archiveSizeLimitExceeded }
                history = try versions.map { version in
                    guard case .object(let fields) = version else { throw VexSignError.corruptedArchive }
                    return try release(version: text(fields["version"]) ?? "", build: text(fields["buildVersion"]),
                                       date: text(fields["date"]), url: text(fields["downloadURL"]), hash: text(fields["sha256"]))
                }
            } else {
                history = [try release(version: row.version, build: text(row.extra["buildVersion"]), date: row.versionDate,
                                       url: row.downloadURL, hash: text(row.extra["sha256"]))]
            }
            return CatalogApp(bundleIdentifier: row.bundleIdentifier, displayName: row.name,
                              sourceFeedIDs: [source], versionHistory: history)
        }
    }

    private static func validator(_ value: String?) -> String? {
        guard let value, !value.isEmpty, value.utf8.count <= 512,
              !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        return value
    }

    static func fetchResponse(_ request: URLRequest) async throws -> Response {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        let session = URLSession(configuration: configuration, delegate: NoCatalogRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (stream, raw) = try await session.bytes(for: request)
        guard let response = raw as? HTTPURLResponse, response.url == request.url else { throw URLError(.badServerResponse) }
        var data = Data()
        if response.statusCode == 200 {
            let limit = RepositoryImporter.maximumBytes
            guard raw.expectedContentLength <= Int64(limit) else { throw URLError(.dataLengthExceedsMaximum) }
            for try await byte in stream {
                try Task.checkCancellation()
                guard data.count < limit else { throw URLError(.dataLengthExceedsMaximum) }
                data.append(byte)
            }
        }
        return Response(status: response.statusCode, bytes: data, eTag: response.value(forHTTPHeaderField: "ETag"),
                        lastModified: response.value(forHTTPHeaderField: "Last-Modified"))
    }
}

private final class NoCatalogRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
