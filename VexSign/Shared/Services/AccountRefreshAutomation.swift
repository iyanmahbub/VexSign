//  AccountRefreshAutomation.swift
//  VexSign

import Foundation

enum AccountRefreshReminderReason: String, Codable, CaseIterable, Sendable {
    case sessionNeedsAuthentication
    case approvalRequired
}

enum AccountRefreshAutomationDecision: Equatable, Sendable {
    case skip
    /// Open the foreground review; the user supplies every approval there.
    case openReview
    case remind(AccountRefreshReminderReason)

    var reason: AccountRefreshReminderReason? {
        if case .remind(let reason) = self { return reason }
        return nil
    }
}

enum AccountRefreshAutomationPolicy {
    static func decide(
        isEnabled: Bool,
        hasDueRefresh: Bool,
        sessionReady: Bool,
        fromBackground: Bool
    ) -> AccountRefreshAutomationDecision {
        guard isEnabled, hasDueRefresh else { return .skip }
        if !fromBackground { return .openReview }
        guard sessionReady else { return .remind(.sessionNeedsAuthentication) }
        return .remind(.approvalRequired)
    }
}
