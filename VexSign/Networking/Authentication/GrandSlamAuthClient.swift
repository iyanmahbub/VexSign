//  GrandSlamAuthClient.swift
//  VexSign

import Foundation
import NativeSigning
import SideSign

actor GrandSlamAuthClient {
    enum Reply: Sendable {
        case trustedDevice
        case sms(phoneID: String)
        case verificationCode(String)
    }

    private let account: @MainActor @Sendable () -> NativeSigningManager
    private var operation: NativeAccountOperation?
    private var starting = false
    private var timer: Task<Void, Never>?
    private var retirement: Task<Void, Never>?

    init(account: @escaping @MainActor @Sendable () -> NativeSigningManager) {
        self.account = account
    }

    deinit {
        timer?.cancel()
        retirement?.cancel()
    }

    /// Probes noncredential metadata only. The active provider remains subject to explicit consent.
    func clientIdentity(for configuration: AnisetteConfiguration) async throws -> AnisetteClientIdentity {
        guard configuration.protocolKind == .v3, let endpoint = configuration.endpoint else {
            throw VexSignError.invalidInput("Select an HTTPS v3 provider.")
        }
        return try await AnisetteClientIdentity.fetch(from: endpoint)
    }

    /// Reuses a saved account session. A first sign-in still requires the supported account credentials.
    func resumeSavedAccount() async throws -> UUID {
        guard !starting, operation == nil else { throw VexSignError.signing("An account request is already active.") }
        starting = true
        defer { starting = false }
        let manager = await account()
        let started = try await manager.revalidate()
        if Task.isCancelled {
            await manager.cancelAuthentication(operationID: started.id)
            throw CancellationError()
        }
        operation = started
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(120)) }
            catch { return }
            await self?.cancel(id: started.id)
        }
        retirement = Task { [weak self] in
            await started.waitUntilFinished()
            await self?.clear(id: started.id)
        }
        return started.id
    }

    func prompts(for id: UUID) -> AsyncStream<SideSignTwoFactorBroker.Challenge> {
        guard operation?.id == id, let stream = operation?.challenges else { return AsyncStream { $0.finish() } }
        return stream
    }

    func reply(_ reply: Reply, operationID: UUID, challengeID: UUID) async throws -> Bool {
        guard operation?.id == operationID else { throw VexSignError(.operationCancelled, message: "The account request is no longer active.") }
        let response: TwoFactorResponse
        switch reply {
        case .trustedDevice: response = .requestTrustedDevice
        case .sms(let phoneID): response = .requestSMS(phoneID: phoneID)
        case .verificationCode(let code): response = .verificationCode(code)
        }
        return try await account().submitTwoFactor(response, operationID: operationID, challengeID: challengeID)
    }

    func cancel(id: UUID) async {
        guard operation?.id == id else { return }
        await account().cancelAuthentication(operationID: id)
        clear(id: id)
    }

    /// Only an exact locally usable identity may be reused. No certificate revocation is exposed.
    func requireReusableIdentity(id: UUID, team: String) async throws -> UUID {
        guard await Self.hasReusableIdentity(in: account(), id: id, team: team) else {
            throw VexSignError.certificate("No matching signing certificate is available for this team.")
        }
        return id
    }

    @MainActor
    private static func hasReusableIdentity(in manager: NativeSigningManager, id: UUID, team: String) async -> Bool {
        await manager.listSigningIdentities().filter { identity in
            identity.id == id && identity.teamIdentifier == team && identity.phase == .certificateRecorded &&
                identity.certificateHash != nil && (identity.certificateExpiresAt ?? .distantPast) > Date()
        }.count == 1
    }

    private func clear(id: UUID) {
        guard operation?.id == id else { return }
        timer?.cancel()
        timer = nil
        retirement?.cancel()
        retirement = nil
        operation = nil
    }
}
