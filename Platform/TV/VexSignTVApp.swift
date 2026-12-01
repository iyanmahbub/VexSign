//  VexSignTVApp.swift
//  VexSign

import SwiftUI

@main
struct VexSignTVApp: App {
	@StateObject private var store = CompanionStore.shared

	var body: some Scene {
		WindowGroup {
			TVRootView()
				.environmentObject(store)
				.preferredColorScheme(.dark)
		}
	}
}

// MARK: - Root

struct TVRootView: View {
	@EnvironmentObject private var store: CompanionStore

	var body: some View {
		Group {
			if store.isConfigured {
				TVHomeView()
			} else {
				TVConnectView()
			}
		}
		.task {
			store.connectIfNeeded()
		}
	}
}
