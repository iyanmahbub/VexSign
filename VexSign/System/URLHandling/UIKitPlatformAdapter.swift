//  UIKitPlatformAdapter.swift
//  VexSign

import UIKit
import NimbleExtensions

/// Concrete iOS/UIKit implementation of `PlatformSystemAdapting`.
/// Isolates `UIApplication`, `UIAlertController`, `UIActivityViewController`,
/// `UIPasteboard`, haptics, and `Toast` presentation from Domain and Application code.
@MainActor
final class UIKitPlatformAdapter: PlatformSystemAdapting {
    func openExternalURL(_ url: URL) {
        UIApplication.shared.open(url)
    }

    func pasteboardString() -> String? {
        UIPasteboard.general.string
    }

    func dismissKeyboard() {
        UIApplication.shared.endEditing()
    }

    func restartOrSuspendApp() {
        UIApplication.shared.suspendAndReopen()
    }

    func shareItems(_ items: [Any]) {
        UIActivityViewController.show(activityItems: items)
    }

    func notifySuccess(_ message: String, systemImage: String) {
        Toast.success(message, systemImage: systemImage)
    }

    func notifyInfo(_ message: String, systemImage: String) {
        Toast.info(message, systemImage: systemImage)
    }

    func notifyError(_ message: String, sticky: Bool) {
        Toast.error(message, duration: sticky ? .sticky : .long)
    }

    func presentDestructiveConfirmation(title: String, message: String, onConfirm: @escaping () -> Void) {
        DestructiveConfirm.present(title: title, message: message, confirm: onConfirm)
    }

    func presentYesNoAlert(title: String, message: String, confirmTitle: String, onConfirm: @escaping () -> Void) {
        UIAlertController.showAlertWithCancel(
            title: title,
            message: message,
            actions: [
                UIAlertAction(title: confirmTitle, style: .destructive) { _ in
                    onConfirm()
                }
            ]
        )
    }

    func presentImportConsentAlert(
        title: String,
        message: String,
        confirmTitle: String,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        guard let presenter = UIApplication.topViewController() else {
            // No presenter means no consent. Fail closed: report the decline so
            // staged private-key bytes are removed instead of left on disk.
            onCancel()
            return
        }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: confirmTitle, style: .destructive) { _ in onConfirm() })
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel) { _ in onCancel() })
        presenter.present(alert, animated: true)
    }

    func presentIncomingIPAReview(filename: String, targets: [LiveContainerTarget], preferGuest: Bool,
                                  onImport: @escaping () -> Void, onHandoff: @escaping (LiveContainerTarget) -> Void,
                                  onCancel: @escaping @MainActor @Sendable () -> Void) {
        guard let presenter = UIApplication.topViewController(), presenter.viewIfLoaded?.window != nil,
              presenter.presentedViewController == nil, !presenter.isBeingPresented, !presenter.isBeingDismissed,
              presenter.transitionCoordinator == nil,
              !(presenter is UIAlertController), !AppLockManager.shared.isLocked else {
            onCancel()
            return
        }
        let decision = IncomingIPAAlertDecision(onCancel: onCancel)
        let alert = UIAlertController(title: filename,
            message: .localized("Choose how to open this IPA. LiveContainer receives a copy and handles guest import itself."),
            preferredStyle: .alert)
        let library = UIAlertAction(title: .localized("Import to VexSign Library"), style: .default) { _ in
            decision.choose(onImport)
        }
        if !preferGuest { alert.addAction(library) }
        for target in targets {
            let action = UIAlertAction(title: .localized("Import into %@", arguments: target.name), style: .default) { _ in
                decision.choose { onHandoff(target) }
            }
            alert.addAction(action)
            if preferGuest, alert.preferredAction == nil { alert.preferredAction = action }
        }
        if preferGuest { alert.addAction(library) }
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel) { _ in decision.cancel() })
        presenter.present(alert, animated: true)
    }

    func presentErrorWithCopy(title: String, message: String) {
        UIAlertController.showErrorWithCopy(title: title, message: message)
    }

    /// Routed through `Haptics`: the platform adapter used to be a second implementation of
    /// the same feedback, with its own `prepare()` and its own main-thread assumption.
    func triggerHapticFeedback(success: Bool) {
        if success { Haptics.success() } else { Haptics.error() }
    }
}


@MainActor
private final class IncomingIPAAlertDecision {
    private var onCancel: (@MainActor @Sendable () -> Void)?

    init(onCancel: @escaping @MainActor @Sendable () -> Void) { self.onCancel = onCancel }

    func choose(_ action: () -> Void) {
        guard onCancel != nil else { return }
        guard !AppLockManager.shared.isLocked else { cancel(); return }
        onCancel = nil
        action()
    }

    func cancel() {
        let cleanup = onCancel
        onCancel = nil
        cleanup?()
    }

    deinit {
        // UIKit can refuse or dismiss the presentation without selecting an action.
        if let onCancel { Task { @MainActor in onCancel() } }
    }
}
