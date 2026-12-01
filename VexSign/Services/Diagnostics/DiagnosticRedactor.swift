//  DiagnosticRedactor.swift
//  VexSign

import Foundation

/// Export boundary for text that will leave the device. Export and in-app logs
/// share the same recognition rules even though their display markers differ.
enum DiagnosticRedactor {
    static func redact(_ text: String) -> String {
        replaceMarker(in: LogRedaction.redact(text))
    }

    static func replaceMarker(in text: String) -> String {
        text.replacingOccurrences(of: LogRedaction.marker, with: "***REDACTED***")
    }
}
