//  UpdateRulesViewModel.swift
//  VexSign

import Observation

@MainActor
@Observable
final class UpdateRulesViewModel {
    private let provider: any UpdateRulesProviding
    private let bundleID: String
    var rule = PerAppUpdateRule()
    private(set) var original = PerAppUpdateRule()

    init(bundleID: String, provider: any UpdateRulesProviding) {
        self.bundleID = bundleID
        self.provider = provider
        reload()
    }

    func reload() {
        original = provider.rule(forBundleID: bundleID)
        rule = original
    }

    func save() { provider.setRule(rule, forBundleID: bundleID) }
    func reset() { provider.removeRule(forBundleID: bundleID) }
}
