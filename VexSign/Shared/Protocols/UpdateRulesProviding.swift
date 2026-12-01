//  UpdateRulesProviding.swift
//  VexSign

protocol UpdateRulesProviding {
    @MainActor func rule(forBundleID bundleID: String?) -> PerAppUpdateRule
    @MainActor func setRule(_ rule: PerAppUpdateRule, forBundleID bundleID: String?)
    @MainActor func removeRule(forBundleID bundleID: String?)
}
