//  ResumableDownloadCoordinator.swift
//  VexSign

import Foundation
import os

actor ResumableDownloadCoordinator {
    struct Progress: Equatable, Sendable {
        let receivedBytes: Int64
        let expectedBytes: Int64?
        let estimatedSecondsRemaining: TimeInterval?
    }

    private var activeCount = 0

    /// Returns a private, verified artifact. The caller owns the resulting directory.
    /// Resume data is consumed only within this operation and is never persisted by the app.
    func download(
        from source: URL, sha256: String, wifiOnly: Bool = true,
        progress: @escaping @Sendable (Progress) -> Void = { _ in }
    ) async throws -> URL {
        try PackageDownloadURLPolicy.validateInitialURL(source)
        guard source.scheme?.lowercased() == "https", sha256.utf8.count == 64,
              sha256.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
            throw VexSignError.invalidInput("A secure download URL and SHA-256 checksum are required.")
        }
        guard activeCount < 4 else { throw VexSignError.network("Too many package downloads are active.") }
        activeCount += 1
        defer { activeCount -= 1 }
        let files = FileManager.default
        let directory = try DownloadStagingPath.createTemporaryDirectory(label: "VerifiedTransfer")
        let candidate = directory.appendingPathComponent("partial")
        var published = false
        defer {
            if !published {
                do { try files.removeItem(at: directory) }
                catch { FileLogger.warn("Transfer workspace cleanup failed: ***REDACTED***", category: "network") }
            }
        }
        let channel = AsyncThrowingStream<URL, Error>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let configuration = URLSessionConfiguration.background(withIdentifier: "app.vexsign.transfer.\(UUID().uuidString)")
        // A task's checksum and workspace owner are process-local. Do not relaunch
        // the app to publish an orphaned transfer without that verification context.
        configuration.sessionSendsLaunchEvents = false
        configuration.allowsCellularAccess = !wifiOnly
        configuration.allowsExpensiveNetworkAccess = !wifiOnly
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 900
        let worker = BackgroundTransferDelegate(source: source, destination: candidate, results: channel.continuation, progress: progress)
        let callbacks = OperationQueue()
        callbacks.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: configuration, delegate: worker, delegateQueue: callbacks)
        defer { session.invalidateAndCancel() }
        let downloaded = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            var request = URLRequest(url: source)
            request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            session.downloadTask(with: request).resume()
            for try await result in channel.stream { return result }
            try Task.checkCancellation()
            throw VexSignError.network("The package download ended before completion.")
        } onCancel: {
            channel.continuation.finish(throwing: CancellationError())
            session.invalidateAndCancel()
        }
        guard try FileIntegrity.sha256(of: downloaded, cancellationCheck: { try Task.checkCancellation() }) == sha256.lowercased() else {
            throw VexSignError.checksumVerificationFailed
        }
        try Task.checkCancellation()
        let result = directory.appendingPathComponent("package.ipa")
        try files.moveItem(at: downloaded, to: result)
        published = true
        return result
    }
}

/// All mutable transfer counters belong to the serial delegate queue. The actor
/// owns result publication and never shares its workspace state with callbacks.
private final class BackgroundTransferDelegate: NSObject, URLSessionDownloadDelegate {
    private let source: URL
    private let destination: URL
    private let results: AsyncThrowingStream<URL, Error>.Continuation
    private let progress: @Sendable (ResumableDownloadCoordinator.Progress) -> Void
    private struct TransferState: Sendable {
        var limited = false
        var finished = false
        var attempts = 0
        var baseline: (bytes: Int64, time: TimeInterval)?
        var lastReport: TimeInterval = 0
    }
    private let state = OSAllocatedUnfairLock(initialState: TransferState())
    private let maximumBytes = TransferAcceptancePolicy.maximumPackageBytes

    init(
        source: URL, destination: URL, results: AsyncThrowingStream<URL, Error>.Continuation,
        progress: @escaping @Sendable (ResumableDownloadCoordinator.Progress) -> Void
    ) {
        self.source = source
        self.destination = destination
        self.results = results
        self.progress = progress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let time = ProcessInfo.processInfo.systemUptime
        let update = state.withLock { state -> ProgressUpdate in
            guard !state.finished else { return .none }
            guard totalBytesExpectedToWrite <= maximumBytes, totalBytesWritten <= maximumBytes else {
                state.limited = true
                return .stop
            }
            guard time - state.lastReport >= 0.25 || totalBytesWritten == totalBytesExpectedToWrite else { return .none }
            state.lastReport = time
            let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil
            if state.baseline == nil { state.baseline = (totalBytesWritten, time) }
            var eta: TimeInterval?
            if let baseline = state.baseline, let expected, time > baseline.time, totalBytesWritten > baseline.bytes {
                let rate = Double(totalBytesWritten - baseline.bytes) / (time - baseline.time)
                eta = Double(max(0, expected - totalBytesWritten)) / rate
            }
            return .report(.init(receivedBytes: totalBytesWritten, expectedBytes: expected, estimatedSecondsRemaining: eta))
        }
        switch update {
        case .none: break
        case .stop: downloadTask.cancel()
        case .report(let value): progress(value)
        }
    }

    private enum ProgressUpdate: Sendable {
        case none, stop, report(ResumableDownloadCoordinator.Progress)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didResumeAtOffset fileOffset: Int64, expectedTotalBytes: Int64) {
        let invalid = fileOffset < 0 || fileOffset > maximumBytes || expectedTotalBytes > maximumBytes
        state.withLock { state in
            state.baseline = (fileOffset, ProcessInfo.processInfo.systemUptime)
            if invalid { state.limited = true }
        }
        if invalid { downloadTask.cancel() }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let current = state.withLock { $0 }
        guard !current.finished else { return }
        do {
            guard let response = downloadTask.response as? HTTPURLResponse,
                  response.statusCode == 200 || (current.attempts > 0 && response.statusCode == 206),
                  let url = response.url, url.scheme?.lowercased() == "https",
                  url == source || PackageDownloadURLPolicy.permitsRedirect(from: source, to: url) else {
                throw VexSignError.network("The download server returned an invalid response.")
            }
            let resource = try location.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard !current.limited, resource.isRegularFile == true, resource.isSymbolicLink == false,
                  let bytes = resource.fileSize, bytes > 0, Int64(bytes) <= maximumBytes else {
                throw VexSignError.archiveSizeLimitExceeded
            }
            try FileManager.default.moveItem(at: location, to: destination)
            state.withLock { $0.finished = true }
            results.yield(destination)
            results.finish()
        } catch {
            state.withLock { $0.finished = true }
            results.finish(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let current = state.withLock { $0 }
        guard !current.finished else { return }
        if let failure = error as? URLError,
           [.networkConnectionLost, .timedOut, .notConnectedToInternet].contains(failure.code),
           !current.limited, current.attempts < 2,
           let resume = failure.userInfo["NSURLSessionDownloadTaskResumeData"] as? Data,
           !resume.isEmpty, resume.count <= 512 * 1024 {
            state.withLock { $0.attempts += 1 }
            session.downloadTask(withResumeData: resume).resume()
            return
        }
        state.withLock { $0.finished = true }
        let failure: VexSignError = current.limited ? .archiveSizeLimitExceeded : .network("The package download was interrupted.")
        results.finish(throwing: failure)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(PackageDownloadURLPolicy.redirectRequest(from: response.url, to: request))
    }
}
