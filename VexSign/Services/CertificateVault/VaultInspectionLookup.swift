//  VaultInspectionLookup.swift
//  VexSign

import Foundation

enum VaultInspectionLookup {
    static func report(for app: LibraryAppRecord) -> AppBundleInspection? {
        guard let directory = Storage.shared.getAppDirectory(for: app) else { return nil }
        return ImportInspectionStore.read(from: directory)
    }
}
