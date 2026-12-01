//  SigningQueueCoordinator.swift
//  VexSign

import Foundation

actor SigningQueueCoordinator {
    enum State: Equatable, Sendable {
        case idle, preflighting, cloning, patching, signing, completed, failed
    }

    private let gate = SigningExecutionGate()
    private let thermalState: @Sendable () -> ProcessInfo.ThermalState
    private var identities: [String: String] = [:]
    private(set) var state: State = .idle

    init(thermalState: @escaping @Sendable () -> ProcessInfo.ThermalState = { ProcessInfo.processInfo.thermalState }) {
        self.thermalState = thermalState
    }

    func run<Workspace: Sendable, Patched: Sendable, Output: Sendable>(
        preflight: @Sendable () async throws -> Void,
        clone: @Sendable () async throws -> Workspace,
        patch: @Sendable (Workspace) async throws -> Patched,
        sign: @Sendable (Patched) async throws -> Output
    ) async throws -> Output {
        try await gate.acquire()
        do {
            try Task.checkCancellation()
            state = .preflighting
            try await waitForCooling()
            try await preflight()
            try Task.checkCancellation()
            state = .cloning
            let workspace = try await clone()
            try Task.checkCancellation()
            state = .patching
            let patched = try await patch(workspace)
            try await waitForCooling()
            try Task.checkCancellation()
            state = .signing
            let output = try await sign(patched)
            state = .completed
            await gate.release()
            return output
        } catch {
            state = .failed
            await gate.release()
            throw error
        }
    }

    func requireContinuity(identifier: String, fingerprint: String) throws {
        if let previous = identities[identifier], previous != fingerprint {
            throw VexSignError.signing("The update requires the certificate used for the previous build.")
        }
        guard identities[identifier] != nil || identities.count < 4_096 else {
            throw VexSignError.signing("The signing queue has reached its identity tracking limit.")
        }
    }

    func recordContinuity(identifier: String, fingerprint: String) {
        identities[identifier] = fingerprint
    }

    private func waitForCooling() async throws {
        for _ in 0..<30 {
            try Task.checkCancellation()
            switch thermalState() {
            case .nominal, .fair: return
            default: try await Task.sleep(for: .seconds(2))
            }
        }
        throw VexSignError.signing("The device is too warm to start signing. Try again after it cools.")
    }
}
