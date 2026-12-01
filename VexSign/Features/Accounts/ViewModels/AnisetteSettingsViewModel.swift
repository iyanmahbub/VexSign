//  AnisetteSettingsViewModel.swift
//  VexSign

import Foundation
import Observation

@MainActor
@Observable
final class AnisetteSettingsViewModel {
    private(set) var currentDescriptor: AnisetteConfiguration?
    let useCase: AnisetteProviderUseCase

    var isConfigured: Bool { currentDescriptor != nil }

    init(useCase: AnisetteProviderUseCase) {
        self.useCase = useCase
        reload()
    }

    func reload() { currentDescriptor = useCase.currentConfiguration }
}
