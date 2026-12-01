//  FilePreviewReading.swift
//  VexSign

import Foundation

@MainActor
protocol FilePreviewReading {
    /// Size on disk, so a read can be refused before it happens.
    func size(at url: URL) -> Int64
    func text(at url: URL) -> String?
    func plistText(at url: URL) -> String?
    func plist(at url: URL) -> Any?
    func data(at url: URL) -> Data?
    func head(of url: URL, count: Int) -> Data?
}
