import Foundation
import AppKit

/// Everything a provider needs to produce tasks.
protocol TaskProvider: AnyObject {
    var provider: AIProvider { get }
    func scan() -> [AITask]
}

/// Resolves a task to a floating, focusable window and activates it.
enum WindowActivator {
    /// Bring another app forward by bundle id.
    static func activate(bundleID: String) {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
            launch(bundleID: bundleID)
            return
        }
        app.activate(options: [.activateAllWindows])
    }

    static func launch(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: cfg, completionHandler: nil)
    }

    /// Raise a specific window by title substring, falling back to app activation.
    /// Requires no special entitlements, but matching a window title only works
    /// when Screen Recording is granted; we degrade silently otherwise.
    static func focusWindow(ownerName: String, titleContains needle: String? = nil) -> Bool {
        let opts = CGWindowListOption(arrayLiteral: .optionOnScreenOnly, .excludeDesktopElements)
        guard let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for w in list {
            guard let owner = w[kCGWindowOwnerName as String] as? String, owner == ownerName else { continue }
            if let needle, let title = w[kCGWindowName as String] as? String,
               !title.localizedCaseInsensitiveContains(needle) { continue }
            // Window focusing via accessibility API is private-ish; we just activate
            // the owning app, which brings its key window forward.
            activate(ownerName: owner)
            return true
        }
        return false
    }

    private static func activate(ownerName: String) {
        for app in NSWorkspace.shared.runningApplications where app.localizedName == ownerName {
            app.activate(options: [.activateAllWindows])
            return
        }
    }

    /// Open a deep link that selects a session, then make sure the target app is
    /// actually in front. Verified on this machine: Electron apps (Claude Code,
    /// ChatGPT) accept the URL but stay in the background, so the activation is
    /// not an optimisation — without it the click looks like a no-op.
    static func open(url: URL, activating bundleID: String?) {
        guard let bundleID,
              let app = NSRunningApplication
                .runningApplications(withBundleIdentifier: bundleID)
                .first(where: { $0.activationPolicy != .prohibited }),
              let appURL = app.bundleURL
        else {
            NSWorkspace.shared.open(url)
            if let bundleID {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { launch(bundleID: bundleID) }
            }
            return
        }

        // Hand the URL to the instance that is already running, so the session opens
        // in the user's existing window instead of a fresh launch.
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: cfg) { _, _ in }
        app.activate(options: [.activateAllWindows])
    }
}
