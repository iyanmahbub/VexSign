//  TaskCorrelationService.swift
//  VexSign

import Foundation

struct TaskCorrelationService {
    /// Only IDs the task center actually holds are returned. A missing ID is
    /// never replaced with a guessed title.
    @MainActor
    func correlatedTitles() -> [String: String] {
        var names: [String: String] = [:]
        let center = UnifiedTaskCenter.shared
        for task in center.tasks + center.history {
            let keys: [String?] = [task.id, task.context?.signingTaskID, task.context?.importTaskID]
            for key in keys.compactMap({ $0 }) {
                names[key] = task.title
            }
        }
        return names
    }
}
