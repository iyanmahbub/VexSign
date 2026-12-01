//  VexSignControlWidget.swift
//  VexSign

import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct RefreshExpiringAppsIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Expiring Apps"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

@available(iOS 18.0, *)
struct OpenVexSignSignerIntent: AppIntent {
    static var title: LocalizedStringResource = "Open VexSign Signer"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

@available(iOS 18.0, *)
struct VexSignRefreshControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.vexsign.control.refresh") {
            ControlWidgetButton(action: RefreshExpiringAppsIntent()) {
                Label("Refresh Expiring Apps", systemImage: "arrow.clockwise.circle.fill")
            }
        }
        .displayName("Refresh Expiring Apps")
        .description("Trigger a quick refresh for expiring signed apps.")
    }
}

@available(iOS 18.0, *)
struct VexSignSignerControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.vexsign.control.signer") {
            ControlWidgetButton(action: OpenVexSignSignerIntent()) {
                Label("Open VexSign Signer", systemImage: "signature")
            }
        }
        .displayName("Open VexSign Signer")
        .description("Launch VexSign directly to the signing workspace.")
    }
}
