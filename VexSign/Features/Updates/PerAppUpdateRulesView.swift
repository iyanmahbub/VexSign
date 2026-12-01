//  PerAppUpdateRulesView.swift
//  VexSign

import SwiftUI
import NimbleViews
import NimbleExtensions

struct PerAppUpdateRulesView: View {
	@Environment(\.dismiss) private var dismiss
	@State private var model: UpdateRulesViewModel

	let appName: String
	let bundleID: String
	let currentVersion: String?

	init(model: UpdateRulesViewModel, appName: String, bundleID: String, currentVersion: String?) {
		_model = State(initialValue: model)
		self.appName = appName
		self.bundleID = bundleID
		self.currentVersion = currentVersion
	}

	@WorkspaceQuery(\.repositories, order: .name) private var sources: [RepositoryRecord]

	@WorkspaceQuery(\.certificates, order: .stored) private var certificates: [CertificateRecord]

	var body: some View {
		NBNavigationView(.localized("Update Rules"), displayMode: .inline) {
			NBList(.localized("Update Rules")) {
				NBSection(.localized("App")) {
					VStack(alignment: .leading, spacing: 4) {
						Text(appName)
							.font(.headline)
						Text(verbatim: bundleID)
							.font(.caption.monospaced())
							.foregroundStyle(.secondary)
							.textSelection(.enabled)
					}
					.accessibilityElement(children: .combine)
				}

				NBSection(.localized("Updates")) {
					Toggle(isOn: $model.rule.disableUpdates) {
						Label(.localized("Disable Updates"), systemImage: "bell.slash.fill")
					}
					.tint(Color.userTint)

				if !model.rule.disableUpdates {
					Toggle(isOn: ignoreVersionOn) {
							Label(.localized("Ignore This Version"), systemImage: "eye.slash")
						}
						.tint(Color.userTint)
						if model.rule.ignoredVersion != nil, let version = model.rule.ignoredVersion {
							Text(verbatim: String.localized("Version %@ is ignored; newer versions still appear.", arguments: version))
								.font(.caption)
								.foregroundStyle(.secondary)
						}
					}
				} footer: {
					Text(.localized("Disabled apps never appear in update checks, the badge or Update All. Ignoring a version only skips that exact release."))
				}

				NBSection(.localized("Repositories")) {
					Picker(.localized("Preferred Source"), selection: preferredSourceBinding) {
						Text(.localized("Source Priority")).tag("")
						ForEach(Array(sources), id: \.id) { source in
							Text(source.name ?? .localized("Unknown")).tag(source.identifier ?? "")
						}
					}
					.pickerStyle(.menu)

					Picker(.localized("Ignore Source"), selection: ignoredSourceBinding) {
						Text(.localized("None")).tag("")
						ForEach(Array(sources), id: \.id) { source in
							Text(source.name ?? .localized("Unknown")).tag(source.identifier ?? "")
						}
					}
					.pickerStyle(.menu)
				} footer: {
					Text(.localized("When several repositories publish this app, the preferred source wins over the general source priority. The ignored source never triggers an update."))
				}

				NBSection(.localized("Signing")) {
					Picker(.localized("Certificate"), selection: pinnedCertificateBinding) {
						Text(.localized("Default")).tag("")
						ForEach(Array(certificates), id: \.id) { cert in
							Text(cert.nickname ?? cert.uuid ?? .localized("Certificate")).tag(cert.uuid ?? "")
						}
					}
					.pickerStyle(.menu)

					Toggle(isOn: $model.rule.preserveSigningOptions) {
						Label(.localized("Preserve Signing Options"), systemImage: "paintbrush")
					}
					.tint(Color.userTint)
				} footer: {
					Text(.localized("Updates of this app are signed with the pinned certificate. Custom signing options (name, identifier, tweaks) carry over to the new version."))
				}

				Button(role: .destructive) {
					model.reset()
					dismiss()
				} label: {
					Label(.localized("Reset to Defaults"), systemImage: "arrow.counterclockwise")
				}
			}
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					Button(.localized("Cancel")) { dismiss() }
				}
				ToolbarItem(placement: .topBarTrailing) {
					Button(.localized("Save")) {
						model.save()
						dismiss()
					}
					.font(Theme.Typography.rowTitle)
					.disabled(model.rule.isEmpty && model.original.isEmpty)
				}
			}
			.onAppear {
				model.reload()
			}
		}
	}

	// MARK: - Bindings

	/// Toggle representation of "ignore the currently offered version".
	private var ignoreVersionOn: Binding<Bool> {
		Binding(
			get: { model.rule.ignoredVersion != nil && !model.rule.ignoredVersion!.isEmpty },
			set: { on in
				model.rule.ignoredVersion = on ? (currentVersion ?? "1.0") : nil
			}
		)
	}

	private var preferredSourceBinding: Binding<String> {
		Binding(
			get: { model.rule.preferredSourceID ?? "" },
			set: { model.rule.preferredSourceID = $0.isEmpty ? nil : $0 }
		)
	}

	private var ignoredSourceBinding: Binding<String> {
		Binding(
			get: { model.rule.ignoredSourceID ?? "" },
			set: { model.rule.ignoredSourceID = $0.isEmpty ? nil : $0 }
		)
	}

	private var pinnedCertificateBinding: Binding<String> {
		Binding(
			get: { model.rule.pinnedCertificateUUID ?? "" },
			set: { model.rule.pinnedCertificateUUID = $0.isEmpty ? nil : $0 }
		)
	}
}
