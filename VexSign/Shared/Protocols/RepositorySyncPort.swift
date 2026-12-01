//  RepositorySyncPort.swift
//  VexSign

import Foundation

protocol RepositorySyncPort: Sendable {
    /// Uses the cached feed's validators when supplied; returns a distinct unchanged result.
    func sync(sourceURL: URL, cached: RepositoryFeed?) async throws -> RepositorySyncResult
}

enum RepositorySyncResult: Sendable, Equatable {
    case unchanged
    case updated(RepositoryFeed)
}
