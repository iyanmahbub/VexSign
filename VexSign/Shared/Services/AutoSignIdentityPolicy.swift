//  AutoSignIdentityPolicy.swift
//  VexSign

import Foundation

enum AutoSignIdentityDecision: Equatable, Sendable {
    case allow
    case requireAttendedReview
}

enum AutoSignIdentityPolicy {
    /// `attendedAppleAccountRefresh` is true only for the reviewed refresh screen,
    /// which imports the exact identity Apple returned in the same run.
    static func decide(
        identity: SigningIdentityChoice,
        attendedAppleAccountRefresh: Bool = false
    ) -> AutoSignIdentityDecision {
        if identity == .appleAccount, !attendedAppleAccountRefresh {
            return .requireAttendedReview
        }
        return .allow
    }
}
