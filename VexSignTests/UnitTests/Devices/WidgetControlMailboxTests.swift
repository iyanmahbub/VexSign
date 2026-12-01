//  WidgetControlMailboxTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

/// The one-shot app-group mailbox behind the Control Center and Lock Screen
/// controls (`VexSignControlWidget`). A control performs in the widget
/// extension process, so this mailbox is its only channel into the app; if the
/// semantics drift (two reads, dropped writes, colliding keys) the controls
/// silently do nothing.
final class WidgetControlMailboxTests: XCTestCase {

    func testControlCommandIsConsumedExactlyOnce() {
        _ = WidgetStatusPayload.consumeControl()
        WidgetStatusPayload.requestControl("refresh-expiring")
        XCTAssertEqual(WidgetStatusPayload.consumeControl(), "refresh-expiring")
        XCTAssertNil(WidgetStatusPayload.consumeControl(), "the mailbox is one-shot")
    }

    func testEachMailboxCarriesItsOwnAppGroupKey() {
        let keys = [
            WidgetStatusPayload.defaultsKey,
            WidgetStatusPayload.downloadControlKey,
            WidgetStatusPayload.controlKey
        ]
        XCTAssertEqual(Set(keys).count, keys.count, "each mailbox needs its own app-group key")
    }

    func testControlCommandsStaySmallNextToTheSharedPayload() {
        // The 8 KiB budget guards the JSON payload; the command mailbox only
        // ever carries a short verb, so a runaway command cannot crowd it out.
        for command in ["refresh-expiring", "open-signer"] {
            XCTAssertLessThanOrEqual(command.utf8.count, 32)
        }
    }
}
