//  LiveContainerSettingsView.swift
//  VexSign

import SwiftUI

struct LiveContainerSettingsView: View {
    @EnvironmentObject private var services: AppContainer
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(LiveContainerPreferences.defaultTargetKey) private var preferredTarget = LiveContainerTarget.primary.rawValue
    @AppStorage(LiveContainerPreferences.preferUnsignedKey) private var preferUnsigned = false
    @State private var detected: [LiveContainerTarget] = []

    var body: some View {
        Form {
            Section("Detection") {
                ForEach(LiveContainerTarget.allCases) { target in
                    LabeledContent(target.name) {
                        Text(detected.contains(target) ? "Detected" : "Not detected")
                    }
                }
                Button("Check Again") { refresh() }
            }
            Section {
                Picker("Default LiveContainer", selection: $preferredTarget) {
                    ForEach(LiveContainerTarget.allCases) { target in Text(target.name).tag(target.rawValue) }
                }
                Toggle("Suggest LiveContainer First for New IPAs", isOn: $preferUnsigned)
            } footer: {
                Text("Suggest the selected container first when opening new IPAs. You still choose whether to hand off the file. Guests run inside the installed LiveContainer host, so they do not use a separate signing certificate or free app slot.")
            }
        }
        .navigationTitle("LiveContainer")
        .onAppear { refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }

    private func refresh() { detected = services.liveContainer.availableTargets() }
}
