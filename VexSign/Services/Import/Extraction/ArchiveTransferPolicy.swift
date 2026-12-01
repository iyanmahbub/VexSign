//  ArchiveTransferPolicy.swift
//  VexSign

/// Pairing upload is often transport-bound. Use fast compression when a transfer
/// would otherwise send an uncompressed IPA, without changing export preferences.
enum ArchiveTransferPolicy {
    static func compression(storedIndex: Int, compressForTransfer: Bool) -> ArchiveCompression {
        let choices = ArchiveCompression.allCases
        let selected = choices.indices.contains(storedIndex) ? choices[storedIndex] : .defaultCompression
        return compressForTransfer && selected == .noCompression ? .bestSpeed : selected
    }
}
