//  DeviceWorkspacePorts.swift
//  VexSign

import Foundation

@MainActor
protocol DeviceRegistryProviding {
    func devices() async throws -> [ManagedDeviceRecord]
    func refreshFromPairingRecord() async throws -> [ManagedDeviceRecord]
    func verify(deviceID: String) async throws -> ManagedDeviceRecord
    func recordFailure(deviceID: String, error: Error) async throws
    func forget(deviceID: String) async throws
}

@MainActor
protocol DeviceInventoryProviding {
    func refresh(deviceID: String, wantedBundleIdentifiers: [String], reconciliationPurpose: String) async throws -> DeviceInventoryReconciliation
    func latestSnapshot(deviceID: String) async throws -> DeviceInventorySnapshot?
    func syncState(deviceID: String) async throws -> DeviceSyncState?
}

@MainActor
protocol DeviceLifecycleProviding {
    func install(_ target: DeviceLifecycleTarget, action: DeviceLifecycleAction) async throws -> DeviceLifecycleResult
    func remove(_ target: DeviceLifecycleTarget) async throws -> DeviceLifecycleResult
}

@MainActor
protocol DeviceBackupsProviding {
    func makeBackup(scope: DeviceBackupScope) async throws -> DeviceBackupResult
    func preview(file: URL, password: String) async throws -> BackupArchiveSnapshot
    func previewContainer(file: URL, password: String?) async throws -> ContainerExportManifest
    func conflicts(archive: BackupArchiveSnapshot, existingBundleIdentifiers: Set<String>) -> [DeviceRestoreConflict]
    func restore(archiveID: UUID, components: BackupComponents) async throws -> BackupRestoreSummary
    func restoreContainer(file: URL, password: String?, authorization: ContainerRestoreAuthorization) async throws -> AppContainerRecord
}

protocol DeviceDiagnosticsRecording: Sendable {
    func record(_ event: DiagnosticEvent) async
}
