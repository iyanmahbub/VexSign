//  Downloading.swift
//  VexSign

import Foundation

/// Starting a package download, and nothing else.
protocol PackageDownloading: AnyObject {
	@discardableResult
	func startPackageDownload(
		from url: URL,
		appName: String?,
		appDescription: String?,
		integrity: DownloadIntegrity.Expectation?
	) -> Download
}

extension DownloadManager: PackageDownloading {
	/// The one production implementation: the existing entry point, with the store's own naming.
	@discardableResult
	func startPackageDownload(
		from url: URL,
		appName: String?,
		appDescription: String?,
		integrity: DownloadIntegrity.Expectation?
	) -> Download {
		startDownload(
			from: url,
			id: UUID().uuidString,
			appName: appName,
			appDescription: appDescription,
			integrity: integrity
		)
	}
}
