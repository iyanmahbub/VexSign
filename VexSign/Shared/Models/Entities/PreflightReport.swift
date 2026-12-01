//  PreflightReport.swift
//  VexSign

import Foundation

struct PreflightReport: Sendable, Codable, Identifiable, Hashable {
    struct Diagnostic: Sendable, Codable, Hashable {
        enum Severity: String, Sendable, Codable, Hashable {
            case information, warning, error
        }

        enum AutoFixAction: String, Sendable, Codable, Hashable {
            case stripExtension, stripWatchApplication, stripUnsupportedAppGroups
        }

        let severity: Severity
        let code: String
        let message: String
        let autoFixAction: AutoFixAction?
    }

    let id: UUID
    let diagnostics: [Diagnostic]
    let resolvedExtensionProfiles: [String: ProvisioningProfile]

    var isReadyToSign: Bool { !diagnostics.contains { $0.severity == .error } }
}
