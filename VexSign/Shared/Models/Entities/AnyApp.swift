//  AnyApp.swift
//  VexSign

import Foundation

struct AnyApp: Identifiable {
	let base: AppInfoPresentable
	var archive: Bool = false
    var installAfterSigning: Bool = false
    var refreshConstraint: RefreshInstallConstraint? = nil

	var id: String {
		base.recordID ?? "\(base.isSigned):\(base.uuid ?? "unavailable")"
	}
}
