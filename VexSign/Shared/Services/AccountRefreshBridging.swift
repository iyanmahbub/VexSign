//  AccountRefreshBridging.swift
//  VexSign

import Foundation

enum AccountRefreshBridging {
    static func receipt(from value: AppleAccountProvisioningReceipt) -> AccountRefreshReceipt {
        AccountRefreshReceipt(profileUUID: value.profileUUID, expiresAt: value.expiresAt)
    }

    static func handoff(from value: AppleAccountSigningHandoff) -> AccountRefreshHandoff {
        AccountRefreshHandoff(
            certificateUUID: value.certificateUUID,
            profileUUID: value.profileUUID,
            bundleIdentifier: value.bundleIdentifier,
            expiresAt: value.expiresAt
        )
    }
}
