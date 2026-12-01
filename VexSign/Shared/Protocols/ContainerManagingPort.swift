//  ContainerManagingPort.swift
//  VexSign

import Foundation

protocol ContainerManagingPort: Sendable {
    /// Creates an isolated workspace and returns its opaque reference.
    func createWorkspace(for packageID: AppPackage.ID) async throws -> UUID

    /// Removes only a workspace owned by this service; absent workspaces may be ignored.
    func removeWorkspace(id: UUID) async throws
}
