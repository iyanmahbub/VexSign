//  PairedTunnelBridge.swift
//  VexSign

import Foundation
import IDeviceSwift

actor PairedTunnelBridge {
    private var submitting = false

    /// The native transport requires an explicitly selected device and rechecks the pairing record.
    /// A receipt acknowledges the request; it does not prove that the app is installed.
    func submit(_ package: AppPackage, archiveURL: URL, bundleURL: URL) async throws {
        guard !submitting else { throw VexSignError.installationRejected }
        guard InstallationAppProxy.hasAcceptedInventoryBridge else { throw VexSignError.tunnelConnectionUnavailable }
        submitting = true
        defer { submitting = false }
        let request = try await PairingBridge.installationRequest()
        let device = try await HeartbeatManager.shared.queryDevice(request: request)
        let metadata = try PairedInstallationValidation.verify(
            bundleAt: bundleURL, expectedIdentifier: package.bundleIdentifier, expectedVersion: package.version, device: device
        )
        guard package.buildNumber == metadata.build,
              let target = DeviceInstallationTarget(
                bundleIdentifier: metadata.identifier, version: metadata.version, build: metadata.build,
                packageSHA256: package.sha256.lowercased(), authorizationExpiresAt: metadata.authorizationExpiresAt,
                verifiedDeviceOS: metadata.verifiedDeviceOS
              ) else { throw VexSignError.installationRejected }
        try Task.checkCancellation()
        guard await PairingBridge.isSelectedForUse(request) else { throw CancellationError() }
        _ = try await InstallationProxy(viewModel: InstallerStatusViewModel())
            .install(at: archiveURL, request: request, target: target)
    }
}
