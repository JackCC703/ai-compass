import Foundation
import AppKit

/// Window-level integration for AI apps with no accessible local session store
/// (ChatGPT Desktop, Gemini Desktop).
///
/// These clients keep conversations inside Electron/Core Data stores that are not
/// readable without decrypting them, so the honest capability is window discovery:
/// every on-screen conversation window becomes a task whose title is the window title
/// (which those apps keep in sync with the active conversation), and whose "status" is
/// derived from whether the window is frontmost and changing.
///
/// This is deliberately labelled as window-level in the UI so the user knows which
/// rows are deep-integrated and which are best-effort.
final class WindowProvider: TaskProvider {
    let provider: AIProvider
    private let bundleID: String
    private let ownerNames: [String]

    // Keep a small history so we can infer "running" from window title churn.
    private var lastTitles: [String: String] = [:]
    private var lastChange: [String: Date] = [:]

    init(provider: AIProvider, bundleID: String, ownerNames: [String]) {
        self.provider = provider
        self.bundleID = bundleID
        self.ownerNames = ownerNames
    }

    static func chatGPT() -> WindowProvider {
        // Verified on this machine: the ChatGPT desktop app ships as com.openai.codex
        // (it is the Codex-branded build), not com.openai.chat.
        WindowProvider(provider: .chatGPT, bundleID: "com.openai.codex", ownerNames: ["ChatGPT"])
    }

    static func gemini() -> WindowProvider {
        WindowProvider(provider: .gemini, bundleID: "com.google.GeminiMacOS", ownerNames: ["Gemini", "Google Gemini"])
    }

    func scan() -> [AITask] {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first != nil else {
            return []
        }
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID
        let opts = CGWindowListOption(arrayLiteral: .optionOnScreenOnly, .excludeDesktopElements)
        guard let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var tasks: [AITask] = []
        var seenTitles: Set<String> = []

        for w in list {
            guard let owner = w[kCGWindowOwnerName as String] as? String,
                  ownerNames.contains(owner) else { continue }
            // Only real content windows: standard layer, reasonable size, has a title.
            let layer = w[kCGWindowLayer as String] as? Int ?? -1
            guard layer == 0 else { continue }
            guard let bounds = w[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Double, let height = bounds["Height"] as? Double,
                  width > 260, height > 180 else { continue }
            guard let title = w[kCGWindowName as String] as? String,
                  !title.isEmpty, !Self.isChrome(title) else { continue }
            if seenTitles.contains(title) { continue }
            seenTitles.insert(title)

            let key = "\(provider.rawValue):\(title)"
            let now = Date()
            let firstSeen = lastChange[key] ?? now
            lastChange[key] = firstSeen

            // Window discovery cannot see turn state. The one honest signal is whether
            // the app is in the foreground — i.e. the user is talking to it right now.
            let status: TaskStatus = frontmost ? .running : .completed
            let detail: String? = frontmost ? "当前前台窗口" : "窗口已打开"

            tasks.append(AITask(
                id: key,
                provider: provider,
                nativeID: title,
                title: title,
                projectPath: nil,
                status: status,
                statusDetail: detail,
                lastActivity: firstSeen,
                startedAt: firstSeen,
                jumpURL: nil,          // focused via app activation, not a deep link
                isAlive: frontmost,
                model: nil,
                tokens: nil,
                isWindowLevel: true
            ))
        }

        let livePrefix = "\(provider.rawValue):"
        for key in lastChange.keys where !seenTitles.contains(String(key.dropFirst(livePrefix.count))) {
            lastChange.removeValue(forKey: key)
            lastTitles.removeValue(forKey: key)
        }
        for t in tasks { lastTitles[t.id] = t.title }
        return tasks
    }

    /// The app name itself leaks as a window title in some states; filter it out.
    private static func isChrome(_ title: String) -> Bool {
        let lower = title.lowercased()
        return lower == "chatgpt" || lower == "gemini" || lower == "google gemini"
            || lower.hasPrefix("enable chatgpt with")
    }

    /// Focus the owning app; the OS raises its key window.
    func focus() {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            app.activate(options: [.activateAllWindows])
        } else {
            WindowActivator.launch(bundleID: bundleID)
        }
    }
}
