//  AppPackage.swift
//  VexSign

import Foundation

struct AppPackage: Sendable, Codable, Identifiable, Hashable {
    enum LifecycleState: String, Sendable, Codable, Hashable {
        case imported, signed, installed
    }

    let id: UUID
    let bundleIdentifier: String
    let displayName: String
    let version: String
    let buildNumber: String
    let minimumOSVersion: String?
    let architectures: [String]
    let entitlements: [String: EntitlementValue]
    let fileSizeBytes: UInt64
    let sha256: String
    let archiveURL: URL
    let expirationDate: Date?
    let lifecycleState: LifecycleState
}

indirect enum EntitlementValue: Sendable, Codable, Hashable {
    case boolean(Bool)
    case string(String)
    case integer(Int64)
    case real(Double)
    case data(Data)
    case date(Date)
    case array([EntitlementValue])
    case dictionary([String: EntitlementValue])
}
