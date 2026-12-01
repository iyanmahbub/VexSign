//  EncryptedBackupViewModel.swift
//  VexSign

import Foundation
import Observation

@MainActor
@Observable
final class EncryptedBackupViewModel {
    private let provider: any EncryptedBackupProviding
    private(set) var preview: EncryptedBackupContents?
    private(set) var isBusy = false

    init(provider: any EncryptedBackupProviding) {
        self.provider = provider
    }

    static func matches(_ password: String, _ confirmation: String) -> Bool {
        password.trimmingCharacters(in: .whitespacesAndNewlines).count >= BackupPolicy.minimumPasswordLength
            && password.utf8.elementsEqual(confirmation.utf8)
    }

    func run(url: URL?, password: String, confirmation: String) async throws -> URL? {
        guard !isBusy, Self.matches(password, confirmation) else {
            throw VexSignError.invalidInput("Enter and confirm the backup passphrase.")
        }
        isBusy = true
        preview = nil
        defer { isBusy = false }
        if let url {
            let contents = try await provider.reviewMetadata(at: url, passphrase: password, confirmation: confirmation)
            try Task.checkCancellation()
            preview = contents
            return nil
        }
        return try await provider.exportMetadata(passphrase: password)
    }
}
