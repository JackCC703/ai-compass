import Foundation
import Combine
import AppKit
import UserNotifications

/// Owns the scan loop, merges provider output, hidden-task filtering, and emits
/// notifications on meaningful status transitions.
final class TaskStore: ObservableObject {
    @Published private(set) var tasks: [AITask] = []
    @Published private(set) var lastScan: Date?
    @Published private(set) var isScanning = false

    static let shared = TaskStore()

    private var providers: [TaskProvider] = []
    private let state = StateStore.shared
    private let scanQueue = DispatchQueue(label: "aicompass.scan", qos: .utility)
    private var timer: Timer?
    private var previousStatus: [String: TaskStatus] = [:]
    private var cancellables = Set<AnyCancellable>()

    private init() {
        providers = [
            ClaudeProvider(),
            CodexProvider(),
            WindowProvider.chatGPT(),
            WindowProvider.gemini(),
        ]
        requestNotificationPermission()
    }

    // MARK: - Lifecycle

    func start(interval: TimeInterval = 4) {
        scan()
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.scan()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Scanning

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        let providers = self.providers

        scanQueue.async { [weak self] in
            var all: [AITask] = []
            for p in providers {
                let found = p.scan()
                all.append(contentsOf: found)
            }
            all.sort {
                if $0.status.priority != $1.status.priority {
                    return $0.status.priority > $1.status.priority
                }
                return $0.lastActivity > $1.lastActivity
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.apply(providerTasks: all)
                self.isScanning = false
                self.lastScan = Date()
            }
        }
    }

    private func apply(providerTasks: [AITask]) {
        let hidden = state.hidden
        let visible = providerTasks.filter { !hidden.contains($0.id) }

        // Detect transitions before replacing the array.
        var next: [String: TaskStatus] = [:]
        for t in visible { next[t.id] = t.status }

        if !previousStatus.isEmpty {
            for t in visible {
                guard let old = previousStatus[t.id] else { continue }
                // Only notify when a task the user cared about reaches a terminal/blocked state.
                guard old != t.status else { continue }
                switch (old, t.status) {
                case (.running, .completed):
                    Notifier.shared.post(title: "任务完成", body: t.title,
                                         subtitle: t.provider.displayName, id: t.id)
                case (.running, .failed), (_, .failed):
                    Notifier.shared.post(title: "执行异常", body: t.title,
                                         subtitle: t.provider.displayName, id: t.id)
                case (_, .needsInput):
                    Notifier.shared.post(title: "等待你的确认", body: t.title,
                                         subtitle: t.provider.displayName, id: t.id)
                default:
                    break
                }
            }
        }
        previousStatus = next
        tasks = visible
    }

    // MARK: - Counts

    var counts: (running: Int, needsInput: Int, failed: Int, completed: Int) {
        var r = 0, n = 0, f = 0, c = 0
        for t in tasks {
            switch t.status {
            case .running: r += 1
            case .needsInput: n += 1
            case .failed: f += 1
            case .completed: c += 1
            }
        }
        return (r, n, f, c)
    }

    var attention: [AITask] {
        tasks.filter { $0.status == .needsInput || $0.status == .failed || $0.status == .running }
    }

    /// How many rows the expanded "live" pane will draw, clamped so the island stays a
    /// glance-sized surface instead of growing into a window.
    var visibleRowEstimate: Int {
        let attentionRows = min(attention.count, 6)
        let completedRows = min(tasks.filter { $0.status == .completed }.count, 3)
        return max(2, attentionRows + completedRows)
    }

    // MARK: - Actions

    func jump(to task: AITask) {
        if let url = task.jumpURL {
            WindowActivator.open(url: url, activating: task.provider.jumpBundleID)
            return
        }
        WindowActivator.activate(bundleID: task.provider.jumpBundleID)
    }

    func hide(_ task: AITask) { state.hide(task.id); scan() }

    // MARK: - Notifications

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, err in
            let line = "notifications granted=\(granted) err=\(err?.localizedDescription ?? "-")\n"
            try? line.write(toFile: "/tmp/aicompass-notify.log", atomically: true, encoding: .utf8)
        }
        UNUserNotificationCenter.current().delegate = Notifier.shared
    }
}

// MARK: - Notifier

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    private var lastPost: [String: Date] = [:]

    func post(title: String, body: String, subtitle: String, id: String) {
        // Debounce: the scan loop runs every few seconds; never spam.
        if let t = lastPost[id], Date().timeIntervalSince(t) < 60 { return }
        lastPost[id] = Date()

        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = subtitle
        content.body = String(body.prefix(140))
        content.sound = .default
        content.userInfo = ["taskID": id]

        let req = UNNotificationRequest(identifier: "\(id)-\(Int(Date().timeIntervalSince1970))",
                                        content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = response.notification.request.content.userInfo["taskID"] as? String,
           let task = TaskStore.shared.tasks.first(where: { $0.id == id }) {
            TaskStore.shared.jump(to: task)
        }
        completionHandler()
    }
}
