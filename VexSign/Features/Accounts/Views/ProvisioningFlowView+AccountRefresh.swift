//  ProvisioningFlowView+AccountRefresh.swift
//  VexSign

import SwiftUI
import NimbleExtensions

extension ProvisioningFlowView {
    @MainActor
    func runAccountRefresh() async {
        guard refreshReview,
              let accountContext = self.accountContext,
              reviewedContextID == accountContext.id,
              let app = selectedApp else {
            errorMessage = .localized("Select the signed app and review this refresh again.")
            return
        }
        guard app.isSigned, let maintenance = services.libraryMaintenance else {
            errorMessage = .localized("Account refresh needs a signed library copy.")
            return
        }
        let device = deviceIdentifier
        guard !device.isEmpty else {
            errorMessage = .localized("Choose the target device before starting the refresh.")
            return
        }
        guard consent.approval.isComplete, consent.regeneration, consent.keyExport else {
            errorMessage = .localized("Approve provisioning, one regeneration and reusing the same signing identity before starting.")
            return
        }

        isProvisioning = true
        provisioningProgress = 0
        provisioningStage = .localized("Refreshing…")
        errorMessage = nil
        refreshResult = nil
        defer { isProvisioning = false }

        let reference: LibraryAppReference
        let request: AccountRefreshRequest
        do {
            reference = try LibraryAppReference(app: app)
            request = try await maintenance.accountRefreshRequest(reference, device: device,
                team: accountContext.team.identifier, requireOriginal: refreshRequiresOriginal)
        } catch {
            errorMessage = OperationOutcomeSanitizer.reason(error.localizedDescription)
            return
        }

        let approval = consent.approval
        let outcomes = services.operationOutcomes
        var provisionedReceipt: AppleAccountProvisioningReceipt?
        let pipeline = AccountRefreshPipeline(
            maintenance: maintenance,
            requireOriginal: refreshRequiresOriginal,
            provision: {
                guard self.contextID == accountContext.id,
                      self.reviewedContextID == accountContext.id else {
                    throw AccountRefreshError.cancelled
                }
                let portalRequest = AppleAccountProvisioningRequest(
                    contextID: accountContext.id,
                    app: reference,
                    deviceIdentifier: device,
                    requireLaterProfile: true,
                    approveRegeneration: true,
                    reuseLibraryIdentity: true,
                    refresh: request
                )
                self.consent.regeneration = false // consumed even when Apple refuses the request
                let receipt = try await self.manager.provision(portalRequest, approval: approval) { progress in
                    guard self.contextID == accountContext.id,
                          self.reviewedContextID == accountContext.id else { return }
                    self.updateStage(progress.stage.title, progress.fraction)
                }
                provisionedReceipt = receipt
                return AccountRefreshBridging.receipt(from: receipt)
            },
            // The coordinator validates the handoff against the provision
            // receipt it just observed; this closure must match the injected
            // no-argument signature or Swift reports an arity error.
            importIdentity: {
                guard self.contextID == accountContext.id, self.reviewedContextID == accountContext.id,
                      let receipt = provisionedReceipt else { throw AccountRefreshError.invalidInput }
                let handoff = try await self.manager.importCertificate(receipt, consentGiven: true)
                guard handoff.matches(app) else { throw AccountRefreshError.appChanged }
                return AccountRefreshBridging.handoff(from: handoff)
            },
            canSubmit: { self.contextID == accountContext.id && self.reviewedContextID == accountContext.id },
            record: { outcome in
                await outcomes.record(outcome)
            }
        )

        let outcome = await pipeline.run(request)
        guard !Task.isCancelled, self.contextID == accountContext.id,
              self.reviewedContextID == accountContext.id else { return }
        switch outcome {
        case .completed(let result):
            refreshResult = result
            consent.keyExport = false
            step = .complete
        case .failed(let error):
            errorMessage = OperationOutcomeSanitizer.reason(error.localizedDescription)
                ?? .localized("The account refresh stopped. No later stage started.")
            step = .review
        }
    }

    /// The signed-in account, derived from the same snapshot the review screens use.
    private var accountContext: AppleAccountContext? {
        guard case .signedIn(let context) = manager.snapshot?.phase else { return nil }
        return context
    }
}
