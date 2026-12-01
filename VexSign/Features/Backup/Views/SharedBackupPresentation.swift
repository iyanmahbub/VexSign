//  SharedBackupPresentation.swift
//  VexSign

import SwiftUI

@MainActor
struct SharedBackupPresentation: ViewModifier {
    @ObservedObject var inbox: SharedBackupInbox

    func body(content: Content) -> some View {
        content.sheet(item: $inbox.staged) { staged in
            // No inner environment scope: the root scope wraps every presentation,
            // and a second one here is the drift the workspace boundary gate rejects.
            SharedBackupRestoreSheet(
                staged: staged,
                onDiscard: { inbox.clear(staged.id) }
            )
        }
    }
}
