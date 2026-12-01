//  InstallationTransportPort.swift
//  VexSign

import Foundation

protocol InstallationTransportPort: Sendable {
    /// Submits a signed package for installation; success confirms submission, not device state.
    func submitInstallation(of package: AppPackage) async throws
}
