//  RefreshInstallReceiptTests.swift
//  VexSign

import IDeviceSwift
import XCTest
@testable import VexSign

final class RefreshInstallReceiptTests: XCTestCase {
    private typealias Fixture = InstallationEvidenceTestFixtures

    private func selection(consent: Bool = true, digest: String? = Fixture.digest) -> DeviceConnectionRequest {
        .init(pairingFile: URL(fileURLWithPath: "/test/pairing.plist"), expectedDeviceIdentifier: Fixture.device,
              protocolConsent: consent, expectedPairingSHA256: digest)
    }

    private func constraint(target: RefreshInstallTarget) -> RefreshInstallConstraint {
        .init(target: target, profileDigest: String(repeating: "b", count: 64), bundleFingerprint: String(repeating: "c", count: 64),
              certificateFingerprint: String(repeating: "d", count: 64), bundleIdentifier: "com.example.app", version: "1.2", build: "7")
    }

    private func receipt(_ termination: RefreshInstallTermination = .installed, trace: TaskContext = Fixture.context(),
                         taskID: String = "attempt", target: RefreshInstallTarget? = nil,
                         prepared: String? = Fixture.digest, startedAt: Date = Fixture.epoch) throws -> RefreshInstallReceipt {
        var context = trace
        context.artifactID = "signed-copy"
        return try termination.receipt(taskID: taskID, expectedTaskID: "attempt", artifactID: "signed-copy", trace: context,
            constraint: constraint(target: try target ?? XCTUnwrap(.paired(selection()))), preparedPackageSHA256: prepared,
            startedAt: startedAt, now: Fixture.epoch.addingTimeInterval(3))
    }

    func testReSelectingSameCredentialDoesNotRestoreOldApproval() throws {
        let reviewed = selection()
        let target = try XCTUnwrap(RefreshInstallTarget.paired(reviewed))
        XCTAssertTrue(target.matches(reviewed))
        XCTAssertEqual(reviewed.binding, selection().binding)
        XCTAssertFalse(target.matches(selection()), "Consent is bound to the reviewed selection, not just the record.")
        XCTAssertFalse(target.matches(selection(digest: String(repeating: "b", count: 64))))
        XCTAssertNil(RefreshInstallTarget.paired(selection(digest: nil)))
        XCTAssertNil(RefreshInstallTarget.paired(selection(consent: false)))
        XCTAssertFalse(RefreshInstallTarget.localOTA.matches(reviewed))
    }

    func testConfirmationNeedsBoundExactPostAcknowledgementProofAndPackagedDigest() throws {
        let valid = try receipt()
        XCTAssertEqual(valid.verification, .confirmed(bundleIdentifier: "com.example.app", installedVersion: "1.2"))
        XCTAssertEqual(valid.packageSHA256, Fixture.digest)
        XCTAssertEqual(try receipt(prepared: String(repeating: "f", count: 64)).verification, .unconfirmed)
        XCTAssertEqual(try receipt(prepared: nil).verification, .unconfirmed)
        var trace = Fixture.context()
        trace.nativeAcknowledgedAt = nil
        XCTAssertEqual(try receipt(trace: trace).verification, .unconfirmed)
        trace = Fixture.context()
        trace.installedApplicationEvidence = Fixture.application(binding: Fixture.otherBinding,
            at: Fixture.epoch.addingTimeInterval(2)).evidence
        XCTAssertEqual(try receipt(trace: trace).verification, .unconfirmed)
        trace.installedApplicationEvidence = Fixture.application(at: Fixture.epoch).evidence
        XCTAssertEqual(try receipt(trace: trace).verification, .unconfirmed)
        trace.installedApplicationEvidence = Fixture.application(build: "8", at: Fixture.epoch.addingTimeInterval(2)).evidence
        XCTAssertEqual(try receipt(trace: trace).verification, .unconfirmed)
    }

    func testReceiptCannotComeFromAnotherTaskRouteOrAnOldHandoff() throws {
        XCTAssertThrowsError(try receipt(taskID: "retired-attempt"))
        XCTAssertThrowsError(try receipt(startedAt: Fixture.epoch.addingTimeInterval(1)))
        XCTAssertThrowsError(try receipt(target: .localOTA))
        var ota = Fixture.context()
        ota.installationMethod = "OTA"
        XCTAssertEqual(try receipt(trace: ota, target: .localOTA).verification, .unconfirmed)
    }

    func testStopAndKnownFailureAreNotSuccessfulEvenWithASameVersionReading() throws {
        let rejected = DeviceTransportError.installationRejected
        let unknown = InstallConfirmation.Failure(verdict: .timedOutVerifying)
        let anotherVersion = InstallConfirmation.Failure(verdict: .installedOtherVersion("1.1"))
        var preparing = Fixture.context()
        preparing.handoffAt = nil
        XCTAssertThrowsError(try receipt(.stopped, trace: preparing)) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(try receipt(.stopped).verification, .unconfirmed)
        XCTAssertEqual(try receipt(.unconfirmed(unknown)).verification, .unconfirmed)
        XCTAssertEqual(try receipt(.unconfirmed(anotherVersion)).verification, .unconfirmed)
        XCTAssertThrowsError(try receipt(.failed(rejected))) { XCTAssertEqual($0 as? DeviceTransportError, rejected) }
        XCTAssertThrowsError(try receipt(.unconfirmed(unknown), trace: preparing)) { XCTAssertTrue($0 is InstallConfirmation.Failure) }
    }
}
