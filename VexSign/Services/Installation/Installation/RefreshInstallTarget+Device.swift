//  RefreshInstallTarget+Device.swift
//  VexSign

import IDeviceSwift

extension RefreshInstallTarget {
    func matches(_ request: DeviceConnectionRequest) -> Bool {
        self == Self.paired(request)
    }

    static func paired(_ request: DeviceConnectionRequest) -> Self? {
        guard request.protocolConsent, let binding = request.binding, binding.isWellFormed else { return nil }
        return .paired(selectionID: request.selectionID, bindingSHA256: binding.sha256)
    }
}
