//  SigningPreflightSnapshot.swift
//  VexSign

struct SigningPreflightSnapshot {
    let options: Options
    let certificateUUID: String?
    let issues: [PreflightIssue]

    func matches(options: Options, certificateUUID: String?, issues: [PreflightIssue]) -> Bool {
        self.options == options && self.certificateUUID == certificateUUID && self.issues == issues
    }
}
