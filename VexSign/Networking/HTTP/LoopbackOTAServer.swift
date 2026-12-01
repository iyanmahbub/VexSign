//  LoopbackOTAServer.swift
//  VexSign

import Foundation
import Security
import Vapor

struct OTAByteRange: Equatable, Sendable {
    let bytes: Range<Int64>

    static func parse(_ header: String, size: Int64) -> Self? {
        guard size > 0, header.utf8.count <= 64, header.lowercased().hasPrefix("bytes=") else { return nil }
        let parts = header.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        func number(_ text: Substring) -> Int64? {
            guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int64(text)
        }
        if parts[0].isEmpty {
            guard let suffix = number(parts[1]), suffix > 0 else { return nil }
            return Self(bytes: (size - min(suffix, size))..<size)
        }
        guard let start = number(parts[0]), start < size else { return nil }
        if parts[1].isEmpty { return Self(bytes: start..<size) }
        guard let last = number(parts[1]), last >= start else { return nil }
        return Self(bytes: start..<(min(last, size - 1) + 1))
    }

    var header: String { "bytes=\(bytes.lowerBound)-\(bytes.upperBound - 1)" }
}

actor LoopbackOTAServer {
    enum Delivery: Sendable { case manifest, transferring, delivered }

    private struct Session {
        let id: UUID
        let application: Application
        let archive: InstallationArchive
        let packageURL: URL
        let readinessPath: String
        let manifestPath: String
        let payloadPath: String
        let manifest: Data
        let size: Int64
        let onDelivery: @Sendable (Delivery) async -> Void
        var manifestClaimed = false
        var activeResponses = 0
        var payloadConsumed = false
        var coverage = OTAPayloadCoverage()
    }

    private var session: Session?
    private var starting = false

    /// Uses the existing device-local CA. The owner must enable system trust before handoff.
    func start(
        package: AppPackage, archive: InstallationArchive, packageURL: URL,
        onDelivery: @escaping @Sendable (Delivery) async -> Void
    ) async throws -> URL {
        guard !starting, session == nil else { throw VexSignError.localServerBindFailed }
        starting = true
        defer { starting = false }
        guard package.fileSizeBytes > 0, let size = Int64(exactly: package.fileSizeBytes) else {
            throw VexSignError.corruptedArchive
        }
        let id = UUID()
        let port = Int.random(in: 49152...65535)
        var random = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, random.count, &random) == errSecSuccess else {
            throw VexSignError.localServerBindFailed
        }
        let token = random.map { String(format: "%02x", $0) }.joined()
        let readinessPath = "/\(token)/ready"
        let readinessURL = try Self.endpoint(port: port, path: readinessPath)
        let manifestPath = "/\(token)/manifest.plist"
        let payloadPath = "/\(token)/payload.ipa"
        let manifestURL = try Self.endpoint(port: port, path: manifestPath)
        let payloadURL = try Self.endpoint(port: port, path: payloadPath)
        let manifest = try Self.manifest(for: package, payloadURL: payloadURL)
        let link = try OTAExporter.installLink(manifestURL: manifestURL)
        let tls = try ServerInstaller.webManagerTLSConfiguration(serverNames: ["127.0.0.1"])
        let application = try await ServerApplicationFactory.make(
            environment: ServerInstaller.env, threads: 1, hostname: "127.0.0.1", bindHost: "127.0.0.1",
            port: port, transport: .https(tls), bodyLimit: "1kb", caseInsensitive: false
        )
        // Vapor's default route logger includes the full path, which is the bearer capability here.
        application.middleware = .init()
        do {
            try Task.checkCancellation()
            application.get("**") { [weak self] request async throws -> Response in
                guard let self else { return Response(status: .notFound) }
                return try await self.respond(request, sessionID: id)
            }
            try application.server.start()
            session = Session(id: id, application: application, archive: archive, packageURL: packageURL,
                              readinessPath: readinessPath, manifestPath: manifestPath, payloadPath: payloadPath,
                              manifest: manifest, size: size,
                              onDelivery: onDelivery)
        } catch {
            do { try await application.asyncShutdown() }
            catch { FileLogger.warn("Loopback listener cleanup failed: ***REDACTED***", category: "install") }
            if Task.isCancelled { throw CancellationError() }
            throw VexSignError.localServerBindFailed
        }
        do {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCredentialStorage = nil
            configuration.connectionProxyDictionary = [:]
            let probe = URLSession(configuration: configuration)
            defer { probe.invalidateAndCancel() }
            var request = URLRequest(url: readinessURL, timeoutInterval: 5)
            request.httpMethod = "HEAD"
            let (_, response) = try await probe.data(for: request)
            guard let http = response as? HTTPURLResponse, http.url == readinessURL, http.statusCode == 204 else {
                throw VexSignError(.httpsTrustRequired, message: "Trust the device-local installation certificate first.")
            }
            return link
        } catch {
            await stop()
            if Task.isCancelled { throw CancellationError() }
            throw VexSignError(.httpsTrustRequired, message: "Trust the device-local installation certificate first.")
        }
    }

    func stop() async {
        guard let current = session else { return }
        session = nil
        do { try await current.application.asyncShutdown() }
        catch { FileLogger.warn("Loopback listener cleanup failed: ***REDACTED***", category: "install") }
    }

    private func respond(_ request: Request, sessionID: UUID) async throws -> Response {
        guard let current = session, current.id == sessionID, request.url.query == nil else {
            return Response(status: .notFound)
        }
        if request.method == .HEAD {
            if WebManagerAuthMiddleware.constantTimeEquals(request.url.path, current.readinessPath) {
                return Response(status: .noContent, headers: ["Cache-Control": "no-store"])
            }
            if WebManagerAuthMiddleware.constantTimeEquals(request.url.path, current.manifestPath), !current.manifestClaimed {
                return Response(status: .ok, headers: ["Content-Type": "application/xml", "Cache-Control": "no-store"])
            }
            if WebManagerAuthMiddleware.constantTimeEquals(request.url.path, current.payloadPath),
               current.manifestClaimed, !current.payloadConsumed {
                return Response(status: .ok, version: request.version, headersNoUpdate: [
                    "Content-Length": String(current.size), "Accept-Ranges": "bytes", "Cache-Control": "no-store"
                ], body: .empty)
            }
            return Response(status: .notFound)
        }
        if WebManagerAuthMiddleware.constantTimeEquals(request.url.path, current.manifestPath), !current.manifestClaimed {
            session?.manifestClaimed = true
            await current.onDelivery(.manifest)
            return Response(status: .ok, headers: ["Content-Type": "application/xml", "Cache-Control": "no-store"],
                            body: .init(data: current.manifest))
        }
        guard current.manifestClaimed, !current.payloadConsumed, current.activeResponses < 4,
              WebManagerAuthMiddleware.constantTimeEquals(request.url.path, current.payloadPath) else {
            return Response(status: .notFound)
        }
        let supplied = request.headers[.range]
        var canonical: String?
        if !supplied.isEmpty {
            guard supplied.count == 1, let raw = supplied.first, let range = OTAByteRange.parse(raw, size: current.size) else {
                return Response(status: .rangeNotSatisfiable, headers: ["Content-Range": "bytes */\(current.size)"])
            }
            canonical = range.header
            request.headers.replaceOrAdd(name: .range, value: range.header)
        }
        request.headers.remove(name: .ifNoneMatch)
        request.headers.remove(name: .ifModifiedSince)
        let rangeHeader = canonical
        session?.activeResponses += 1
        do {
            let response = try await request.fileio.asyncStreamFile(at: current.packageURL.path) { [archive = current.archive] result in
                let succeeded: Bool
                switch result {
                case .success: succeeded = true
                case .failure: succeeded = false
                }
                // Shutdown must outlive this response callback so it cannot wait on its own stream.
                // The bounded response retains its archive until completion has been recorded.
                Task { await self.finishResponse(id: sessionID, range: rangeHeader, succeeded: succeeded, archive: archive) }
            }
            response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            response.headers.replaceOrAdd(name: .acceptRanges, value: "bytes")
            await current.onDelivery(.transferring)
            return response
        } catch {
            await finishResponse(id: sessionID, range: rangeHeader, succeeded: false, archive: current.archive)
            return Response(status: .internalServerError)
        }
    }

    private func finishResponse(id: UUID, range: String?, succeeded: Bool, archive: InstallationArchive) async {
        defer { withExtendedLifetime(archive) {} }
        guard var current = session, current.id == id else { return }
        current.activeResponses = max(0, current.activeResponses - 1)
        let delivered = succeeded && current.coverage.recordSuccessfulResponse(rangeHeader: range, fileSize: current.size)
        if delivered { current.payloadConsumed = true }
        session = current
        if delivered { await current.onDelivery(.delivered) }
    }

    static func manifest(for package: AppPackage, payloadURL: URL) throws -> Data {
        guard payloadURL.scheme == "https", payloadURL.host == "127.0.0.1", payloadURL.port != nil,
              payloadURL.user == nil, payloadURL.password == nil, payloadURL.query == nil, payloadURL.fragment == nil else {
            throw VexSignError.invalidInput("The installation package must use the local HTTPS listener.")
        }
        return try OTAExporter.manifest(OTAPackage(name: package.displayName, bundleIdentifier: package.bundleIdentifier,
                                                 version: package.version, downloadURL: payloadURL, iconURL: nil))
    }

    private static func endpoint(port: Int, path: String) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "127.0.0.1"
        components.port = port
        components.path = path
        guard let url = components.url else { throw VexSignError.localServerBindFailed }
        return url
    }
}
