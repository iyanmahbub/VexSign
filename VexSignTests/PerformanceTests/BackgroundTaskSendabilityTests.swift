//  BackgroundTaskSendabilityTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

/// `BackgroundTaskCompletionGate` and `BackgroundTaskOwnership` are shared across threads but
/// carry no conformance: the gate's completion closure captures a `BGTask`, which the SDK does
/// not mark `Sendable`, so a conformance would have to be `@unchecked` — a new escape in the
/// tracked baseline (`Tools/Validation/security-validation/concurrency-baseline.json`), which this branch must not add.
///
/// They are still safe to share. That safety is by construction, not by conformance:
///
/// - the gate protects its single `Outcome` with `OSAllocatedUnfairLock`;
/// - ownership protects its single claim with `BackgroundWorkCompletionFlag`, also locked;
/// - `BackgroundWorkCancellation`, which *is* `Sendable`, is the only one handed across the
///   actor boundary directly.
final class BackgroundTaskSendabilityTests: XCTestCase {
    /// A generic constraint is the cheapest way to ask the compiler "does this conform?" at compile
    /// time rather than at run time.
    private func requireSendable<T: Sendable>(_ type: T.Type) {}

    func testValueTypesCrossActorBoundariesSafely() {
        requireSendable(BackgroundDownloadWork.self)
        requireSendable(BackgroundTaskCompletionGate.Outcome.self)
        requireSendable(BackgroundTaskCompletionGate.Source.self)
        requireSendable(BackgroundWorkCancellation.self)
        requireSendable(BackgroundWorkCompletionFlag.self)
        requireSendable(LibrarySizeMeasurementKey.self)
        requireSendable(LibrarySizeMeasurementKey.Entry.self)
    }
}
