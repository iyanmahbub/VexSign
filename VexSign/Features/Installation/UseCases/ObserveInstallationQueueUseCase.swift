//  ObserveInstallationQueueUseCase.swift
//  VexSign

import Foundation

@MainActor
final class ObserveInstallationQueueUseCase {
    private let provider: InstallationQueueProviding
    init(provider: InstallationQueueProviding) { self.provider = provider }
    func state() throws -> InstallationQueueState { try provider.state() }
    func changes() -> AsyncStream<Result<InstallationQueueState, Error>> { provider.changes() }
    func setPresented(_ presented: Bool) { provider.setPresented(presented) }
    func sheetDismissed() { provider.sheetDismissed() }
    func activate() { provider.activate() }
    func pause() { provider.pause() }
    func resume() { provider.resume() }
    func clear() { provider.clear() }
    func skip(entryID: String?, failureID: UUID?) { provider.skip(entryID: entryID, failureID: failureID) }
    func retry(entryID: String?, failureID: UUID, useLocalhost: Bool, afterManualDeviceCheck: Bool) {
        provider.retry(entryID: entryID, failureID: failureID, useLocalhost: useLocalhost, afterManualDeviceCheck: afterManualDeviceCheck)
    }
    func stopAfterFailure(failureID: UUID) { provider.stopAfterFailure(failureID: failureID) }
    func setFallbackPresented(_ presented: Bool) { provider.setFallbackPresented(presented) }
}
