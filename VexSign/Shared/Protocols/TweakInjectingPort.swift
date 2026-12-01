//  TweakInjectingPort.swift
//  VexSign

import Foundation

protocol TweakInjectingPort: Sendable {
    /// Applies the requested tweaks to a staged copy; discards the copy on failure or cancellation.
    func inject(tweaks: [URL], into package: AppPackage) async throws -> AppPackage
}
