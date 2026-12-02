//  LibraryMaintenanceActions.swift
//  VexSign

import SwiftUI

struct LibraryMaintenanceActions: View {
    @EnvironmentObject private var services: AppContainer
    @State private var confirmSelfHeal = false
    @State private var isWorking = false
    @State private var renewInAccount = false
    let app: AppInfoPresentable

    var body: some View {
        if app.isSigned, let maintenance = services.libraryMaintenance, let reference = try? LibraryAppReference(app: app) { // try? ok: unregistered rows do not offer Library maintenance
            if services.library.certificate(for: app)?.revoked == true {
                Section("Certificate Self-Heal") {
                    Button("Re-sign with Healthiest Certificate", systemImage: "cross.case") { confirmSelfHeal = true }
                        .disabled(isWorking)
                        .confirmationDialog("Replace the revoked signing identity?", isPresented: $confirmSelfHeal, titleVisibility: .visible) {
                            Button("Re-sign and Keep in Library") {
                                run {
                                    _ = try await maintenance.selfHeal(reference)
                                    Toast.success(String(localized: "Re-signed copy saved to Library"), systemImage: "checkmark.seal")
                                }
                            }
                        } message: {
                            Text("VexSign will use a compatible replacement certificate and keep both copies. The new signature may not install over the existing app or preserve its data. Nothing is uninstalled or installed automatically.")
                        }
                }
            } else {
                let hasOriginal = maintenance.hasOriginal(reference)
                Section("In-Place Refresh") {
                    if hasOriginal {
                        Button("Refresh from Original IPA", systemImage: "arrow.clockwise") {
                            run {
                                let result = try await maintenance.refresh(reference)
                                if case .confirmed = result.verification {
                                    Toast.success(String(localized: "Refreshed app confirmed on the paired device"), systemImage: "checkmark.seal")
                                } else {
                                    Toast.info(String(localized: "Installation was submitted but not confirmed. Check the Home Screen before trying again."))
                                }
                            }
                        }
                        .disabled(isWorking)
                    }
                    Button("Renew Profile with Apple Account", systemImage: "person.crop.circle") { renewInAccount = true }
                        .disabled(isWorking)
                        .sheet(isPresented: $renewInAccount) {
                            NavigationStack { ProvisioningFlowView(refreshReview: true, initialAppUUID: app.uuid, refreshRequiresOriginal: hasOriginal) }
                        }
                    Text(hasOriginal
                         ? "Refresh uses the retained original and a later-expiring profile for the same identity. It does not uninstall the existing app."
                         : "No original IPA is retained. If you renew with Apple Account, VexSign re-signs the current Library copy without uninstalling the existing app.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if isWorking { ProgressView("Working…") }
        }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task { @MainActor in
            defer { isWorking = false }
            do { try await operation() }
            catch { services.platform.notifyError(error.localizedDescription, sticky: true) }
        }
    }
}
