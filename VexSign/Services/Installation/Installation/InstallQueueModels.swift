//  InstallQueueModels.swift
//  VexSign

import Foundation
import NimbleExtensions

/// One queue attempt can end without proof, but a real rejection (before or
/// after handoff) is not a receipt. A stop after handoff ends monitoring only.
enum RefreshInstallTermination {
    case installed
    case unconfirmed(Error)
    case failed(Error)
    case stopped

    func receipt(taskID: String?, expectedTaskID: String?, artifactID: String, trace: TaskContext?,
                 constraint: RefreshInstallConstraint, preparedPackageSHA256: String?,
                 startedAt: Date, now: Date) throws -> RefreshInstallReceipt {
        if case .failed(let error) = self { throw error }
        guard let taskID, !taskID.isEmpty, taskID == expectedTaskID, let trace, trace.artifactID == artifactID,
              let handoff = trace.handoffAt, handoff >= startedAt, handoff <= now else {
            switch self {
            case .unconfirmed(let error), .failed(let error): throw error
            case .stopped: throw CancellationError()
            case .installed: throw LibraryMaintenanceError.sourceMismatch
            }
        }
        let method = constraint.target.method == .idevice ? "paired-device" : "OTA"
        guard trace.installationMethod == method else { throw LibraryMaintenanceError.installRoute }
        let verification: AccountRefreshVerification
        if case .installed = self {
            verification = trace.refreshVerification(for: constraint, preparedPackageSHA256: preparedPackageSHA256,
                startedAt: startedAt, now: now)
        } else {
            verification = .unconfirmed
        }
        let digest = trace.installationPackageSHA256 == preparedPackageSHA256 ? preparedPackageSHA256 : nil
        return .init(taskID: taskID, artifactID: artifactID, constraint: constraint,
            verification: verification, packageSHA256: digest)
    }
}

// MARK: - Failure Presentation

/// Which of four different situations an installer failure actually is.
///
/// They used to collapse into two, which produced two wrong reports: a genuine failure (no
/// pairing file, a broken server) told the user the app "may already be installed", and an
/// install that never started was titled "Installation Not Confirmed" as though iOS had been
/// asked and stayed silent. Separating them is what makes the recovery text actionable.
extension InstallQueue {
	enum FailureKind: Equatable {
	    /// Local HTTPS could not be verified; the fix is trusting the certificate, not retrying.
	    case needsTrust
	    /// iOS was asked and nothing was ever served. No bytes reached the device.
	    case neverStarted
	    /// VexSign finished, but iOS never exposed enough evidence to say either way.
	    case unconfirmed
	    /// The installer reported a real failure.
	    case failed

	    static func resolve(error: Error, needsTrust: Bool) -> FailureKind {
	        if needsTrust { return .needsTrust }
	        switch (error as? InstallConfirmation.Failure)?.verdict {
	        case .some(.timedOutVerifying), .some(.notInstalled), .some(.installedOtherVersion): return .unconfirmed
	        case .some(.timedOutWaiting): return .unconfirmed
	        default: return .failed
	        }
	    }

	    var title: String {
	        switch self {
	        case .needsTrust: return .localized("HTTPS Setup Required")
	        case .neverStarted: return .localized("Install Never Started")
	        case .unconfirmed: return .localized("Installation Not Confirmed")
	        case .failed: return .localized("Install Failed")
	        }
	    }

	    /// What the user can do next. Never a diagnosis of what iOS decided.
	    var summary: String {
	        switch self {
	        case .needsTrust:
	            return .localized("Local HTTPS verification failed. Check the identity in Settings → Installation → Server & SSL, export and install its Root CA profile, then enable Full Trust in iOS Certificate Trust Settings.")
	        case .neverStarted:
	            return .localized("The installation never started, so nothing was sent to iOS. Keep VexSign in the foreground and retry; if iOS never showed its prompt, review the installation method in Settings.")
	        case .unconfirmed:
	            return .localized("VexSign could not confirm installation. If the app is already on your Home Screen, it may already be installed. Review the details below before retrying.")
	        case .failed:
	            return .localized("Installation failed. Review the details below, then retry.")
	        }
	    }

	    /// Whether this is recorded on the task as a failure. An unconfirmed install is not one:
	    /// the device was never heard from either way, and recording a failure it did not report
	    /// is what told users to reinstall an app that was already on their Home Screen.
	    var recordsFailure: Bool { self != .unconfirmed }

	    /// A previous handoff may still have installed the app. Retrying is offered only
	    /// after the user explicitly confirms they checked the device.
	    var requiresDeviceCheckBeforeRetry: Bool { self == .unconfirmed }

	    /// How the unified task record ends.
	    var taskPhase: UnifiedTaskPhase { self == .unconfirmed ? .unconfirmed : .failed }

	    /// Whether the sheet is released rather than held. Only an unconfirmed outcome does that:
	    /// every other kind has a recovery action the user needs to see.
	    var releasesSheet: Bool { self == .unconfirmed }
	}
}

// MARK: - Outcome

/// Per-entry outcome, keyed by the entry's id, so the queue list view can show what happened.
extension InstallQueue {
	enum InstallOutcome: Equatable {
		case pending
		case succeeded
		case guestPrepared
	    case unconfirmed
		case failed(String)
		case skipped

		func canOpenApp(isExport: Bool, identifier: String?) -> Bool {
			self == .succeeded && !isExport && !(identifier ?? "").isEmpty
		}
	}
}

// MARK: - Failure Presentation

extension InstallQueue {
	struct FailurePresentation: Identifiable {
	    let id = UUID()
	    let title: String
	    let message: String
	    let details: String
	    let needsTrust: Bool
	    let canRetryLocally: Bool
        var canRetry: Bool = true
	    let requiresDeviceCheckBeforeRetry: Bool
	    let waitingCount: Int
	}
}