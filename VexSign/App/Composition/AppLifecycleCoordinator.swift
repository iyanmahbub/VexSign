//  AppLifecycleCoordinator.swift
//  VexSign

import Foundation

/// App-shell orchestration only; each subsystem keeps its existing single owner.
/// There is no new scheduler, download manager, task center, or app registry.
@MainActor
enum AppLifecycleCoordinator {
    static func enterBackground() {
        EcosystemMaintenance.schedule()
        AppLockManager.shared.lockIfNeeded()
    }

    static func enterForeground() {
        Task { @MainActor in
            SourceCatalogStore.shared.resetLoadingState()
            LibraryStatusStore.shared.refreshKnown()
            InstallQueue.shared.reconcileOnForeground()
            await applyWidgetControlCommands()
        }
        AppLockManager.shared.authenticateIfNeeded()
    }

    /// Applies one-shot commands written by the Control Center and Lock Screen
    /// controls in the widget extension (`VexSignControlWidget`). The commands
    /// route into the existing flows: the renewal-candidate refresh that
    /// `ReviewAccountRefreshIntent` drives, and the tab selection behind
    /// `OpenVexSignIntent`. Unknown commands are dropped, never logged.
    private static func applyWidgetControlCommands() async {
        guard let command = WidgetStatusPayload.consumeControl() else { return }
        switch command {
        case "refresh-expiring":
            await NativeSigningManager.shared.refreshRenewalCandidates()
        case "open-signer":
            TabSelectionObserver.shared.selectedTab = .home
        default:
            break
        }
    }

    static func launch() async {
        do { try await PairingBridge.recoverLocalStorage() }
        catch {
            // Do not log a credential path or raw file-provider/native error.
            // Bootstrap retries after unlock; it never falls back to Documents.
            FileLogger.error("Pairing storage recovery deferred; unlock and review device bootstrap.", category: "bootstrap")
        }
        // Prime the vault before anything can publish a widget payload or start a
        // backup: `StrictHidingSnapshot` only knows what the vault has published, and
        // an unprimed mirror would report hidden apps as visible.
        _ = AppLockManager.shared
        await SelfUpdateManager.shared.checkOnLaunch()
        await EcosystemMaintenance.run()
        await CertificateExpiryMonitor.checkOnLaunch()
        await ExpiryReminderScheduler().reconcile(ExpiryReminderSource.subjects())
        // Foreground fallback: the system may never launch a scheduled task while
        // the app is in use, so eligible work is reconsidered here. Eligibility,
        // backoff and the overlap guard live in the persistent engine.
        await PersistentAutomationEngine.shared.runDueJobs()
        await StorageRules.warnIfOverLimit()
    }
}
