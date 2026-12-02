//  VaultLiveContainerExportView.swift
//  VexSign

import NimbleViews
import SwiftUI
import UniformTypeIdentifiers

struct VaultLiveContainerExportView: View {
    @EnvironmentObject private var services: AppContainer
    let certificate: VaultCertificate
    @ObservedObject var model: CertificateVaultModel
    @State private var profileURL: URL?
    @State private var selectingProfile = false
    @State private var password = ""

    var body: some View {
        Form {
            Section("LiveContainer Host") {
                Text("Select the original .mobileprovision used to sign the LiveContainer host. It must authorize this Keychain identity. Vault profile metadata alone cannot be exported.")
                Button("Choose Provisioning Profile") { selectingProfile = true }
                if let profileURL { Text(profileURL.lastPathComponent).foregroundStyle(.secondary) }
                SecureField("Export Password", text: $password)
                    .textContentType(.newPassword)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
            }
            Section {
                Button("Share Signing Files", systemImage: "square.and.arrow.up") {
                    guard let profileURL else { return }
                    let exportPassword = password
                    password = ""
                    Task { @MainActor in
                        await model.exportForLiveContainer(certificate, profileURL: profileURL, password: exportPassword) { export in
                            try services.temporarySharing.shareFile(export.url) { withExtendedLifetime(export) {} }
                        }
                    }
                }
                .disabled(profileURL == nil || password.utf8.count < 8 || model.busy)
            } footer: {
                Text("Save and unzip the two files. In LiveContainer’s JIT-less settings, import the .p12 with your export password. Keep the matching .mobileprovision for signing the host. Only share this archive with a destination you trust; it contains your encrypted private key.")
            }
        }
        .dismissableKeyboard()
        .navigationTitle("Export for LiveContainer")
        .fileImporter(isPresented: $selectingProfile, allowedContentTypes: [UTType(filenameExtension: "mobileprovision") ?? .data]) { result in
            switch result {
            case .success(let url): profileURL = url
            case .failure(let error): model.report(error)
            }
        }
    }
}
