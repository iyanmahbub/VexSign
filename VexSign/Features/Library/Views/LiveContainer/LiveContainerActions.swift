//  LiveContainerActions.swift
//  VexSign

import SwiftUI
import UniformTypeIdentifiers
import NimbleExtensions

struct LiveContainerActions: View {
    @EnvironmentObject private var services: AppContainer
    @AppStorage(LiveContainerPreferences.defaultTargetKey) private var preferredTarget = LiveContainerTarget.primary.rawValue
    let app: AppInfoPresentable
    var authorize: (@escaping () -> Void) -> Void = { $0() }
    var onAccepted: () -> Void = {}

    var body: some View {
        ForEach(LiveContainerPreferences.ordered(services.liveContainer.availableTargets(), defaultTarget: preferredTarget)) { target in
            Button("Install in \(target.name)", systemImage: "arrow.down.app") {
                authorize {
                    Task { @MainActor in
                        do {
                            try await services.liveContainer.handoff(LibraryAppReference(app: app), to: target)
                            onAccepted()
                        } catch { services.platform.notifyError(error.localizedDescription, sticky: false) }
                    }
                }
            }
        }
    }
}

struct LiveContainerImportActions: View {
    @EnvironmentObject private var services: AppContainer
    @AppStorage(LiveContainerPreferences.defaultTargetKey) private var preferredTarget = LiveContainerTarget.primary.rawValue

    var body: some View {
        ForEach(LiveContainerPreferences.ordered(services.liveContainer.availableTargets(), defaultTarget: preferredTarget)) { target in
            Button("Import IPA into \(target.name)", systemImage: "arrow.down.app") {
                DocumentPicker.open(UTType.packageArchives, asCopy: false, folder: .apps, onUnavailable: {
                    services.platform.notifyError(String(localized: "Close the current sheet before opening the file picker."), sticky: false)
                }) { urls in
                    guard let url = urls.first else { return }
                    Task { @MainActor in
                        do { try await services.liveContainer.handoff(localArchive: url, to: target) }
                        catch { services.platform.notifyError(error.localizedDescription, sticky: false) }
                    }
                }
            }
        }
    }
}
