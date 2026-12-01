//  EncryptedBackupMetadataView.swift
//  VexSign

import SwiftUI
import UniformTypeIdentifiers
import NimbleViews

@MainActor
struct EncryptedBackupMetadataView: View {
    let model: EncryptedBackupViewModel
    @State private var source: URL?
    @State private var password = ""
    @State private var confirmation = ""
    @State private var operation: Task<Void, Never>?
    @State private var message: String?

    var body: some View {
        Form {
            Button("Choose a backup to review") {
                DocumentPicker.open([.vexBackup], folder: .backups) { source = $0.first }
            }
            if source != nil {
                Button("Switch to export") { source = nil }
            }
            SecureField("Passphrase", text: $password)
            SecureField("Confirm passphrase", text: $confirmation)
            Button(source == nil ? "Export metadata" : "Authenticate and review") {
                let passphrase = password
                let repeated = confirmation
                let url = source
                password = ""
                confirmation = ""
                operation = Task { @MainActor in
                    defer { operation = nil }
                    message = nil
                    do {
                        let output = try await model.run(url: url, password: passphrase, confirmation: repeated)
                        try Task.checkCancellation()
                        if let output { DocumentPicker.export([output]) }
                    } catch {
                        if !Task.isCancelled { message = "Could not open or create the encrypted backup." }
                    }
                }
            }
            .disabled(operation != nil || !EncryptedBackupViewModel.matches(password, confirmation))
            if let preview = model.preview {
                LabeledContent("Repository sources", value: preview.repositorySources.count.formatted())
                LabeledContent("Signing presets", value: preview.signingPresets.count.formatted())
                LabeledContent("App records", value: preview.apps.count.formatted())
                Text("Review only. Nothing was restored.")
            }
            if let message { Text(message) }
        }
        .dismissableKeyboard()
        .navigationTitle("Encrypted Metadata Backup")
        .onDisappear {
            operation?.cancel()
            password = ""
            confirmation = ""
        }
    }
}
