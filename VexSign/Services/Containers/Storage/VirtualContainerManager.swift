//  VirtualContainerManager.swift
//  VexSign

import Foundation

/// Owns isolated storage workspaces only. Guest execution requires the separately
/// admitted runtime; directory creation does not confer platform privileges.
actor VirtualContainerManager: ContainerManagingPort {
    private let store: ContainerStore

    init(root: URL = URL.applicationSupportDirectory.appendingPathComponent("CoreDomain/Containers", isDirectory: true)) {
        store = ContainerStore(root: root)
    }

    func createWorkspace(for packageID: AppPackage.ID) async throws -> UUID {
        try Task.checkCancellation()
        let record = try await store.create(displayName: "Package \(packageID.uuidString) \(UUID().uuidString)", checkpoint: {
            try Task.checkCancellation()
        })
        let raw = Array(record.id.dropFirst(5))
        guard raw.count == 32 else { throw ContainerError.inaccessibleContainer }
        let ranges = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32]
        guard let uuid = UUID(uuidString: ranges.map { String(raw[$0]) }.joined(separator: "-")) else {
            throw ContainerError.inaccessibleContainer
        }
        return uuid
    }

    func removeWorkspace(id: UUID) async throws {
        try Task.checkCancellation()
        let key = "cntr_" + id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        do { try await store.delete(id: key) }
        catch ContainerError.missingContainer { return }
    }
}
