//  LiveContainerBridging.swift
//  VexSign

import Foundation

// Keep the two schemes distinct: either installation can exist without the other.
enum LiveContainerTarget: String, CaseIterable, Identifiable, Sendable {
    case primary = "livecontainer"
    case secondary = "livecontainer2"

    var id: String { rawValue }
    var name: String { self == .primary ? "LiveContainer" : "LiveContainer 2" }

    func installURL(for package: URL) throws -> URL {
        let file = package.isFileURL && (package.host == nil || package.host == "" || package.host == "localhost")
        let loopback = package.scheme == "http" && ["127.0.0.1", "localhost", "[::1]", "::1"].contains(package.host ?? "")
        guard (file || loopback), package.user == nil, package.password == nil, !package.path.isEmpty else {
            throw LiveContainerHandoffError.invalidPackageURL
        }
        var link = URLComponents()
        link.scheme = rawValue
        link.host = "install"
        // Encode even '+' and existing '%' escapes, so URLQueryItem's decoded
        // value is the exact nested URL regardless of query parser conventions.
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard let encoded = package.absoluteString.addingPercentEncoding(withAllowedCharacters: unreserved) else {
            throw LiveContainerHandoffError.invalidPackageURL
        }
        link.percentEncodedQuery = "url=" + encoded
        guard let url = link.url else { throw LiveContainerHandoffError.invalidPackageURL }
        return url
    }
}

enum LiveContainerHandoffError: LocalizedError {
    case invalidPackageURL, unavailable, busy, locked

    var errorDescription: String? {
        switch self {
        case .invalidPackageURL: "LiveContainer requires a local IPA transfer URL."
        case .unavailable: "The selected LiveContainer could not be opened. Check that it is installed and try again."
        case .busy: "A LiveContainer transfer is already in progress. Wait for it to finish and try again."
        case .locked: "Unlock the app in VexSign before sending it to LiveContainer."
        }
    }
}

@MainActor
protocol LiveContainerBridging: Sendable {
    func availableTargets() -> [LiveContainerTarget]
    func handoff(_ app: LibraryAppReference, to target: LiveContainerTarget) async throws
    func handoff(localArchive: URL, to target: LiveContainerTarget) async throws
}

struct UnavailableLiveContainerBridge: LiveContainerBridging {
    func availableTargets() -> [LiveContainerTarget] { [] }
    func handoff(_ app: LibraryAppReference, to target: LiveContainerTarget) async throws { throw LiveContainerHandoffError.unavailable }
    func handoff(localArchive: URL, to target: LiveContainerTarget) async throws { throw LiveContainerHandoffError.unavailable }
}

/// A preference changes the suggested action, never silently sends an IPA to
/// another app or changes an existing automatic signing/installation job.
enum LiveContainerPreferences {
    static let preferUnsignedKey = "VexSign.liveContainer.preferUnsigned"
    static let defaultTargetKey = "VexSign.liveContainer.defaultTarget"

    static func ordered(_ targets: [LiveContainerTarget], defaultTarget: String) -> [LiveContainerTarget] {
        guard let preferred = LiveContainerTarget(rawValue: defaultTarget), targets.contains(preferred) else { return targets }
        return [preferred] + targets.filter { $0 != preferred }
    }
}
