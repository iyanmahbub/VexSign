//  LiveContainerTransferServer.swift
//  VexSign

import Foundation
import Security
import Vapor

/// A guest transfer is not an OTA install. Serve just one staged IPA on an
/// ephemeral loopback port, with no manifest, TLS trust changes or LAN route.
actor LiveContainerTransferServer {
    private struct Transfer: Sendable {
        let id: UUID
        let path: String
        let package: URL
        let byteCount: Int
        let workspace: InstallationArchive
        let application: Application
    }

    private var transfer: Transfer?
    private var streaming = false

    func start(id: UUID, workspace: InstallationArchive, package: URL,
               onDelivered: @escaping @Sendable () async -> Void) async throws -> URL {
        let port = Int.random(in: 49152...65535)
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess,
              let byteCount = try package.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              byteCount > 0, Int64(byteCount) <= TransferAcceptancePolicy.maximumPackageBytes else {
            throw VexSignError.corruptedArchive
        }
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        let path = "/\(token)/guest.ipa"
        guard transfer == nil, let url = URL(string: "http://127.0.0.1:\(port)\(path)") else {
            throw VexSignError.localServerBindFailed
        }
        let application = try await ServerApplicationFactory.make(
            environment: ServerInstaller.env, threads: 1, hostname: "127.0.0.1", bindHost: "127.0.0.1",
            port: port, transport: .http, bodyLimit: "1kb", caseInsensitive: false
        )
        application.middleware = .init() // Do not log the bearer path.
        do {
            try Task.checkCancellation()
            application.get("**") { [weak self] request async throws -> Response in
                guard let self else { return Response(status: .notFound) }
                return try await self.respond(request, id: id, onDelivered: onDelivered)
            }
            try application.server.start()
            transfer = .init(id: id, path: path, package: package, byteCount: byteCount, workspace: workspace, application: application)
            return url
        } catch {
            do { try await application.asyncShutdown() }
            catch { FileLogger.warn("Could not shut down guest transfer listener.", category: "install") }
            throw error
        }
    }

    func stop(id: UUID) async {
        guard let current = transfer, current.id == id else { return }
        transfer = nil
        streaming = false
        do { try await current.application.asyncShutdown() }
        catch { FileLogger.warn("Could not shut down guest transfer listener.", category: "install") }
    }

    private func respond(_ request: Request, id: UUID,
                         onDelivered: @escaping @Sendable () async -> Void) async throws -> Response {
        guard let current = transfer, current.id == id, request.url.query == nil, !streaming,
              WebManagerAuthMiddleware.constantTimeEquals(request.url.path, current.path) else {
            return Response(status: .notFound)
        }
        if request.method == .HEAD {
            return Response(status: .ok, version: request.version, headersNoUpdate: [
                "Content-Length": String(current.byteCount), "Cache-Control": "no-store", "Accept-Ranges": "none"
            ], body: .empty)
        }
        guard request.method == .GET else { return Response(status: .methodNotAllowed) }
        // Only a complete GET consumes the capability. Do not return 304 or a partial body.
        request.headers.remove(name: .range)
        request.headers.remove(name: .ifNoneMatch)
        request.headers.remove(name: .ifModifiedSince)
        streaming = true
        do {
            let response = try await request.fileio.asyncStreamFile(at: current.package.path) { [workspace = current.workspace] result in
                Task {
                    defer { withExtendedLifetime(workspace) {} }
                    if case .success = result { await onDelivered() }
                    else { await self.allowRetry(id: id) }
                }
            }
            response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            response.headers.replaceOrAdd(name: .acceptRanges, value: "none")
            return response
        } catch {
            allowRetry(id: id)
            throw error
        }
    }

    private func allowRetry(id: UUID) {
        if transfer?.id == id { streaming = false }
    }
}
