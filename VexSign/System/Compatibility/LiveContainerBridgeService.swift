//  LiveContainerBridgeService.swift
//  VexSign

import Foundation
import UIKit

@MainActor
final class LiveContainerBridgeService: LiveContainerBridging {
    private let bundleURL: (LibraryAppReference) throws -> URL
    private let server = LiveContainerTransferServer()
    private var invocation: UUID?
    private var stopping = false
    private var expiry: Task<Void, Never>?
    private var background: UIBackgroundTaskIdentifier = .invalid

    init(bundleURL: @escaping (LibraryAppReference) throws -> URL) {
        self.bundleURL = bundleURL
    }

    func availableTargets() -> [LiveContainerTarget] {
        LiveContainerTarget.allCases.filter { target in
            guard let url = URL(string: "\(target.rawValue)://") else { return false }
            return UIApplication.shared.canOpenURL(url)
        }
    }

    func handoff(_ app: LibraryAppReference, to target: LiveContainerTarget) async throws {
        try requireAccess(app)
        let lease = try AppOperationRegistry.shared.acquire(AppOperationRegistry.key(app))
        defer { withExtendedLifetime(lease) {} }
        let source = try bundleURL(app)
        try await handoff(to: target, app: app) { destination in
            try await Self.stage(bundle: source, archive: nil, to: destination)
        }
    }

    func handoff(localArchive: URL, to target: LiveContainerTarget) async throws {
        guard localArchive.isFileURL else { throw LiveContainerHandoffError.invalidPackageURL }
        let scoped = localArchive.startAccessingSecurityScopedResource()
        defer { if scoped { localArchive.stopAccessingSecurityScopedResource() } }
        try await handoff(to: target, app: nil) { destination in
            try await Self.stage(bundle: nil, archive: localArchive, to: destination)
        }
    }

    private func handoff(to target: LiveContainerTarget, app: LibraryAppReference?,
                         stage: (URL) async throws -> Void) async throws {
        try requireAccess(app)
        guard availableTargets().contains(target) else { throw LiveContainerHandoffError.unavailable }
        guard invocation == nil else { throw LiveContainerHandoffError.busy }
        let id = UUID()
        invocation = id
        do {
            let workspace = try InstallationArchive()
            let file = workspace.directory.appendingPathComponent("guest.ipa")
            try await stage(file)
            try Task.checkCancellation()
            try requireAccess(app)
            let url = try await server.start(id: id, workspace: workspace, package: file) { [weak self] in
                await self?.stop(id)
            }
            // The private library choice may have been locked or hidden while starting Vapor.
            try requireAccess(app)
            try Task.checkCancellation()
            background = UIApplication.shared.beginBackgroundTask(withName: "LiveContainer IPA transfer") { [weak self] in
                Task { @MainActor in await self?.stop(id) }
            }
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(90)) }
                catch { return }
                await self?.stop(id)
            }
            let link = try target.installURL(for: url)
            let accepted = await withCheckedContinuation { continuation in
                UIApplication.shared.open(link, options: [:]) { continuation.resume(returning: $0) }
            }
            guard accepted else { throw LiveContainerHandoffError.unavailable }
        } catch {
            await stop(id)
            throw error
        }
    }

    private func requireAccess(_ app: LibraryAppReference?) throws {
        let locks = AppLockManager.shared
        guard !locks.isLocked else { throw LiveContainerHandoffError.locked }
        if let app, locks.isStrictlyHidden(app.uuid) || (locks.isAppLocked(app.uuid) && !locks.isSessionUnlocked(app.uuid)) {
            throw LiveContainerHandoffError.locked
        }
    }

    private func stop(_ id: UUID) async {
        guard invocation == id, !stopping else { return }
        stopping = true
        expiry?.cancel()
        expiry = nil
        let assertion = background
        background = .invalid
        await server.stop(id: id)
        if assertion != .invalid { UIApplication.shared.endBackgroundTask(assertion) }
        invocation = nil
        stopping = false
    }

    private nonisolated static func stage(bundle: URL?, archive: URL?, to target: URL) async throws {
        if let bundle {
            try StoragePreflight.checkBundle(bundle, copies: 2, destination: target.deletingLastPathComponent())
            try AppArchiver.archive(appDir: bundle, to: target, compression: .bestSpeed)
        } else if let archive {
            var coordinationError: NSError?
            var staged: Result<Void, Error>?
            NSFileCoordinator().coordinate(readingItemAt: archive, options: .withoutChanges, error: &coordinationError) { readable in
                staged = Result {
                    let values = try readable.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                    guard values.isRegularFile == true, values.isSymbolicLink != true, let bytes = values.fileSize, bytes > 0,
                          Int64(bytes) <= TransferAcceptancePolicy.maximumPackageBytes else { throw VexSignError.corruptedArchive }
                    try StoragePreflight.check(bytes: Int64(bytes), copies: 1, at: target.deletingLastPathComponent())
                    try AppFileHandler.copyArchive(from: readable, to: target, checkpoint: { try Task.checkCancellation() })
                }
            }
            if let coordinationError { throw coordinationError }
            guard let staged else { throw VexSignError.corruptedArchive }
            try staged.get()
        }
        try Task.checkCancellation()
        let summary = try IPAArchiveInspector.summarize(target, useUnicodePaths: false)
        guard summary.hasPayloadDirectory, summary.payloadAppBundleCount == 1 else { throw VexSignError.corruptedArchive }
    }
}
