//  ArchiveInspectingPort.swift
//  VexSign

import Foundation

protocol ArchiveInspectingPort: Sendable {
    /// Validates an archive before returning metadata; rejects unsafe paths and unsupported binaries.
    func inspect(archiveAt url: URL) async throws -> AppPackage
}
