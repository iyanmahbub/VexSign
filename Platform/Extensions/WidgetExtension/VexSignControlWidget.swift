//  VexSignControlWidget.swift
//  VexSign

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Control intents

/// Control Center / Lock Screen trigger for the expiring-apps refresh.
///
/// The intent performs in the widget extension process, where the renewal
/// machinery does not exist, so it hands the request to the app through the
/// same one-shot app-group mailbox the Live Activity controls use. The app
/// applies it on activation by refreshing the renewal candidates the way
/// `ReviewAccountRefreshIntent` does; nothing is renewed or re-signed by the
/// control itself.
@available(iOS 18.0, *)
struct RefreshExpiringAppsControlIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Expiring Apps"
    static var description = IntentDescription("Refreshes the expiring-apps list VexSign shows for renewal review. Nothing is renewed or re-signed by the control itself.")

    func perform() async throws -> some IntentResult {
        WidgetStatusPayload.requestControl("refresh-expiring")
        return .result()
    }
}

/// Control Center / Lock Screen trigger that opens the signer.
///
/// `openAppWhenRun` brings VexSign forward (the `OpenVexSignIntent` behavior),
/// and the queued command lets the activation path land on the signing
/// dashboard instead of wherever the app was left.
@available(iOS 18.0, *)
struct OpenSignerControlIntent: AppIntent {
    static var title: LocalizedStringResource = "Open VexSign Signer"
    static var description = IntentDescription("Opens VexSign at the signer.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        WidgetStatusPayload.requestControl("open-signer")
        return .result()
    }
}

// MARK: - Control widget

/// Quick controls for the two most common flows: refreshing the expiring-apps
/// list and opening the signer. Registered by `VexSignWidgetExtensionBundle`
/// behind an availability gate so iOS 17 keeps its Home Screen widgets.
@available(iOS 18.0, *)
struct VexSignControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.vexsign.controls.quick") {
            ControlWidgetButton(intent: RefreshExpiringAppsControlIntent()) {
                Label("Refresh Expiring Apps", systemImage: "arrow.clockwise")
            }
            ControlWidgetButton(intent: OpenSignerControlIntent()) {
                Label("Open VexSign Signer", systemImage: "signature")
            }
        }
        .displayName("VexSign")
    }
}
