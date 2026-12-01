//  SigningCompletionAction.swift
//  VexSign

enum SigningCompletionAction {
    case done, install, share, library

    func shouldInstall(automaticInstall: Bool) -> Bool {
        automaticInstall || self == .install
    }
}
