//  HTTPTimeoutPolicy.swift
//  VexSign

import Foundation

enum HTTPTimeoutPolicy {
    /// One-off package file downloads (direct-install IPAs).
    static let packageDownload: TimeInterval = 60
    /// Firmware IPSW downloads, which are large and slow on poor links.
    static let firmwareDownload: TimeInterval = 120
    /// Small JSON metadata calls (API health, premium URL lists, feeds).
    static let metadataFetch: TimeInterval = 30
}
