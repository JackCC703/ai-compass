import Foundation
import SwiftUI
import Combine

/// Persistent user state: hidden tasks and UI prefs.
/// Lives at ~/Library/Application Support/AICompass/state.json
final class StateStore: ObservableObject {
    @Published private(set) var hidden: Set<String> = []

    static let shared = StateStore()

    private let fileURL: URL
    private let queue = DispatchQueue(label: "aicompass.state", qos: .utility)

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AICompass", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("state.json")
        load()
    }

    // MARK: - Load / Save

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data) else { return }
        hidden = Set(state.hiddenTasks)
    }

    private func save() {
        let snapshot = PersistedState(hiddenTasks: Array(hidden))
        let url = fileURL
        queue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: - Hidden tasks

    func hide(_ taskID: String) {
        hidden.insert(taskID)
        save()
    }

    func unhide(_ taskID: String) {
        hidden.remove(taskID)
        save()
    }
}
