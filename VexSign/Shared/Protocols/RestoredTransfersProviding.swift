//  RestoredTransfersProviding.swift
//  VexSign

import Foundation

struct RestoredTransfer: Hashable, Identifiable, Sendable {
    enum State: Hashable, Sendable {
        case restartRequired, resumeAvailable
    }

    let source: URL
    let digest: String
    let wifiOnly: Bool
    let state: State

    var id: Self { self }
}

protocol RestoredTransfersProviding: Sendable {
    func restoredTransfers() async throws -> [RestoredTransfer]
    /// Returns an owned artifact only after validating its checksum.
    func retry(_ entry: RestoredTransfer) async throws -> URL
}
