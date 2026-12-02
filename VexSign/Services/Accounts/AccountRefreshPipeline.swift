//  AccountRefreshPipeline.swift
//  VexSign

import Foundation

@MainActor
struct AccountRefreshPipeline {
    let maintenance: any LibraryMaintenanceProviding
    let requireOriginal: Bool
    let provision: @MainActor () async throws -> AccountRefreshReceipt
    let importIdentity: @MainActor () async throws -> AccountRefreshHandoff
    let canSubmit: @MainActor () -> Bool
    let record: OperationOutcomeRecording

    func run(_ request: AccountRefreshRequest) async -> ManualAccountRefreshCoordinator.Outcome {
        await ManualAccountRefreshCoordinator().run(request, steps: .init(
            provision: provision,
            importIdentity: importIdentity,
            sign: { handoff in
                try Task.checkCancellation()
                guard canSubmit() else { throw AccountRefreshError.cancelled }
                return try await maintenance.signAccountRefresh(request, handoff: handoff, requireOriginal: requireOriginal)
            },
            install: { artifact in
                try Task.checkCancellation()
                guard canSubmit() else { throw AccountRefreshError.cancelled }
                return try await maintenance.submitAccountRefresh(artifact, request: request)
            },
            record: record
        ))
    }
}
