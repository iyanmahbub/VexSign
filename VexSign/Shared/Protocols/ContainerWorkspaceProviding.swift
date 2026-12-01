//  ContainerWorkspaceProviding.swift
//  VexSign

import Foundation

protocol ContainerWorkspaceProviding: Sendable {
    func prepare() async throws -> ContainerRecoveryReport
    func list() async throws -> [AppContainerRecord]
    func usage(id: String) async throws -> ContainerUsage
    func record(id: String) async throws -> AppContainerRecord
    func create(displayName: String, detail: String, application: ContainerAppReference?, checkpoint: (@Sendable () throws -> Void)?) async throws -> AppContainerRecord
    func rename(id: String, to name: String) async throws -> AppContainerRecord
    func update(id: String, detail: String?, compatibility: ContainerCompatibility?, runtimeHint: ContainerRuntimeHint?) async throws -> AppContainerRecord
    func setPreference(id: String, key: String, value: ContainerPreferenceValue?) async throws -> AppContainerRecord
    func associate(id: String, application: ContainerAppReference?) async throws -> AppContainerRecord
    func addResource(id: String, from source: URL, relativePath: String, checkpoint: (@Sendable () throws -> Void)?) async throws -> AppContainerRecord
    func removeResource(id: String, relativePath: String) async throws -> AppContainerRecord
    func duplicate(id: String, displayName: String, checkpoint: (@Sendable () throws -> Void)?) async throws -> AppContainerRecord
    func delete(id: String) async throws
}

protocol ContainerArchivesProviding: Sendable {
    func export(id: String, password: String?, checkpoint: (@Sendable () throws -> Void)?) async throws -> ContainerExport
    func exportDocument(id: String, password: String?) async -> ContainerArchiveFile?
    func restore(file: URL, password: String?, authorization: ContainerRestoreAuthorization, checkpoint: (@Sendable () throws -> Void)?) async throws -> AppContainerRecord
    func inspect(file: URL, password: String?) async throws -> ContainerExportManifest
}

protocol ContainerHandoffProviding: Sendable {
    func handoff(route: ContainerHandoffRoute, bundleIdentifier: String, openURL: URL?) async -> ContainerHandoffOutcome
}

protocol ContainerTaskReporting: Sendable {
    func begin(title: String, subtitle: String, subjectID: String?) async -> String
    func transition(id: String, to phase: UnifiedTaskPhase, progress: Double?, error: String?) async
}
