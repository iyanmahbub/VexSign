//  CheckUpdatesIntent.swift
//  VexSign

import AppIntents

struct CheckUpdatesIntent: AppIntent {
    static var title: LocalizedStringResource = "Check App Updates"
    static var description = IntentDescription("Refreshes repositories and checks the library without installing anything.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try Task.checkCancellation()
        await AppUpdateChecker.shared.checkNow()
        try Task.checkCancellation()
        return .result(dialog: "Update check finished. Open VexSign to review available updates.")
    }
}
