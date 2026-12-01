//  InstallationCoordinator.swift
//  VexSign

import Foundation

actor InstallationCoordinator: InstallationTransportPort {
    enum Mode: Sendable { case loopback, pairedTunnel }
    enum State: Equatable, Sendable {
        case idle, preparing, servingManifest, transferring, handedOffToSystem, completed, failed

        func receiving(_ delivery: LoopbackOTAServer.Delivery) -> Self {
            switch (self, delivery) {
            case (.preparing, .manifest): return .servingManifest
            case (.servingManifest, .transferring): return .transferring
            case (.servingManifest, .delivered), (.transferring, .delivered): return .handedOffToSystem
            default: return self
            }
        }
    }

    private let server: LoopbackOTAServer
    private let tunnel: PairedTunnelBridge
    private let selectMode: @MainActor @Sendable () throws -> Mode
    private let openLink: @MainActor @Sendable (URL) async -> Bool
    private var active: UUID?
    private var deadline: Task<Void, Never>?
    private(set) var state: State = .idle

    init(
        server: LoopbackOTAServer = LoopbackOTAServer(), tunnel: PairedTunnelBridge = PairedTunnelBridge(),
        selectMode: @escaping @MainActor @Sendable () throws -> Mode,
        openLink: @escaping @MainActor @Sendable (URL) async -> Bool
    ) {
        self.server = server
        self.tunnel = tunnel
        self.selectMode = selectMode
        self.openLink = openLink
    }

    deinit { deadline?.cancel() }

    func submitInstallation(of package: AppPackage) async throws {
        guard active == nil, package.lifecycleState == .signed else { throw VexSignError.installationRejected }
        if let expiration = package.expirationDate, expiration <= Date() { throw VexSignError.provisioningProfileExpired }
        let id = UUID()
        active = id
        state = .preparing
        do {
            let mode = try await selectMode()
            try Task.checkCancellation()
            let archive = try InstallationArchive()
            defer { withExtendedLifetime(archive) {} }
            let work = archive.directory.appendingPathComponent("work", isDirectory: true)
            let staged = try APFSWorkspaceStorage().stage(package, in: work)
            let source = work.appendingPathComponent("input.ipa")
            switch mode {
            case .pairedTunnel:
                try await tunnel.submit(package, archiveURL: source, bundleURL: staged.app)
                state = .handedOffToSystem
                finish(id, completed: true)
            case .loopback:
                var expectation = SignatureVerifier.Expectation.alreadySigned
                expectation.declaredBundleIdentifier = package.bundleIdentifier
                try SignatureVerifier.verify(bundleAt: staged.app, expectation: expectation).requireAcceptable()
                let link = try await server.start(package: package, archive: archive, packageURL: source) { [weak self] event in
                    await self?.receive(event, id: id)
                }
                try Task.checkCancellation()
                guard await openLink(link) else { throw VexSignError.installationRejected }
                // The system may deliver the whole file while the URL handoff is still returning.
                if active == id {
                    deadline = Task { [weak self] in
                        do { try await Task.sleep(for: .seconds(180)) }
                        catch { return }
                        await self?.expire(id)
                    }
                }
            }
        } catch {
            await server.stop()
            finish(id, completed: false)
            throw error
        }
    }

    private func receive(_ event: LoopbackOTAServer.Delivery, id: UUID) async {
        guard active == id else { return }
        state = state.receiving(event)
        if state == .handedOffToSystem {
            await server.stop()
            finish(id, completed: true)
        }
    }

    private func expire(_ id: UUID) async {
        guard active == id else { return }
        await server.stop()
        finish(id, completed: false)
    }

    private func finish(_ id: UUID, completed: Bool) {
        guard active == id else { return }
        deadline?.cancel()
        deadline = nil
        active = nil
        // Completion covers the transport only; it is not installed-app evidence.
        state = completed ? .completed : .failed
    }
}
