//  UnattendedSigningGrantSection.swift
//  VexSign

import SwiftUI
import NimbleExtensions

struct UnattendedSigningGrantSection: View {
    @EnvironmentObject var services: AppContainer
	@AppStorage("vexsign.selectedCert") private var _selectedCertificate: Int = 0
	@State private var _grant: UnattendedSigningGrant?
    private struct Review {
        let certificate: CertificateRecord
        let fingerprint: String
        let lifetime: UnattendedSigningGrant.Lifetime
    }
    @State private var _review: Review?
    @State private var _selectedFingerprint: String?
	@State private var _now = Date()

	private var _certificate: CertificateRecord? {
		services.workspace.snapshot.certificates[safe: _selectedCertificate]
	}

	private var _decision: UnattendedSigningGrant.Decision {
		UnattendedSigningGrant.decision(
			grant: _grant,
			scope: .signAndQueueUpdates,
			certificateUUID: _certificate?.uuid,
            certificateFingerprint: _selectedFingerprint,
			now: _now
		)
	}

	var body: some View {
		Section {
			VStack(alignment: .leading, spacing: Theme.Spacing.xSmall) {
				Text(_decision.isAuthorized
					? String.localized("Allowed")
					: String.localized("Not allowed"))
					.font(.subheadline.weight(.semibold))
				Text(_decision.explanation).font(.caption).foregroundStyle(.secondary)
				if _decision.isAuthorized, let grant = _grant {
					Text(String.localized("Until %@", arguments: grant.expiresAt.formatted(date: .abbreviated, time: .shortened)))
						.font(.caption).foregroundStyle(.secondary)
				}
			}
			.accessibilityElement(children: .combine)

			if _certificate?.uuid == nil || _selectedFingerprint == nil {
				Text(String.localized("Select a certificate before allowing background signing."))
					.font(.caption).foregroundStyle(.secondary)
			} else {
				Menu(_decision.isAuthorized
					? String.localized("Allow again for…")
					: String.localized("Allow background signing for…")) {
					ForEach(UnattendedSigningGrant.Lifetime.allCases) { lifetime in
                        Button(lifetime.title) {
                            if let cert = _certificate, let fingerprint = _selectedFingerprint {
                                _review = Review(certificate: cert, fingerprint: fingerprint, lifetime: lifetime)
                            }
                        }
					}
				}
			}

			if let grant = _grant, grant.revokedAt == nil {
				Button(String.localized("Turn Off Background Signing"), role: .destructive) {
					UnattendedSigningGrantStore.revoke()
					_reload()
				}
			}
		} header: {
			Text(String.localized("Background Signing"))
		} footer: {
			Text(String.localized("Lets scheduled checks sign found updates with the selected certificate while you are not using VexSign. It ends by itself, and you can turn it off at any time. Without it, scheduled checks only notify you. Runs you start yourself are not affected."))
		}
		.confirmationDialog(
			String.localized("Allow background signing?"),
			isPresented: Binding(
				get: { _review != nil },
				set: { if !$0 { _review = nil } }
			),
			titleVisibility: .visible
		) {
            if let review = _review {
                Button(String.localized("Allow for %@", arguments: review.lifetime.title)) { _issue(review) }
            }
			Button(String.localized("Cancel"), role: .cancel) { _review = nil }
		} message: {
			Text(String.localized("VexSign will be able to sign app updates with the selected certificate in the background. Only this certificate is covered; choosing another one ends the permission."))
		}
        .task(id: _certificate) { _reload() }
	}

	private func _reload() {
		_now = Date()
        _grant = UnattendedSigningGrantStore.current()
        do { _selectedFingerprint = try _certificate.flatMap { try services.certificates.signingFingerprint($0) } }
        catch { _selectedFingerprint = nil }
    }

    private func _issue(_ review: Review) {
        _review = nil
        do {
            guard let current = _certificate, current.id == review.certificate.id, current.uuid == review.certificate.uuid,
                  let uuid = current.uuid, try services.certificates.signingFingerprint(current) == review.fingerprint,
                  let grant = UnattendedSigningGrant.issue(scope: .signAndQueueUpdates, certificateUUID: uuid,
                    certificateFingerprint: review.fingerprint, lifetime: review.lifetime),
                  UnattendedSigningGrantStore.save(grant) else { throw LibraryMaintenanceError.identityUnavailable }
        } catch { services.platform.notifyError(error.localizedDescription, sticky: false) }
        _reload()
    }
}
