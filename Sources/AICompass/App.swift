import SwiftUI
import AppKit
import Combine

@main
struct AICompassApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    init() {
        // Headless diagnostic path: `AICompass --probe`
        if CommandLine.arguments.contains("--probe") {
            Probe.run()
        }
    }

    var body: some Scene {
        // The island is an NSPanel owned by the delegate; the app itself needs no
        // main window. A Settings scene keeps ⌘, working.
        Settings {
            SettingsView()
                .frame(width: 460, height: 420)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: IslandPanel?
    private var hosting: NSHostingView<IslandRootView>?
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()
    private var lastAppliedHeight: CGFloat = 0

    private let expandedSize = NSSize(width: 472, height: 404)
    private var collapsedSize: NSSize { ScreenMetrics.collapsedSize }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Persist the reason for any Objective-C exception that would otherwise only
        // surface as a SIGTRAP from AppKit's _crashOnException.
        NSSetUncaughtExceptionHandler { ex in
            let msg = "\(ex.name.rawValue): \(ex.reason ?? "?")\n\(ex.callStackSymbols.prefix(20).joined(separator: "\n"))"
            try? msg.write(toFile: "/tmp/aicompass-exception.log", atomically: true, encoding: .utf8)
        }
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupIsland()
        TaskStore.shared.start(interval: 4)
        runJumpTestIfRequested()

        NotificationCenter.default.addObserver(
            self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    /// `AICompass --jump <task-id-substring>` drives the real jump path once the run
    /// loop is up. Used to verify deep links and app activation end to end.
    private func runJumpTestIfRequested() {
        guard let i = CommandLine.arguments.firstIndex(of: "--jump"),
              i + 1 < CommandLine.arguments.count else { return }
        let needle = CommandLine.arguments[i + 1]
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            let tasks = TaskStore.shared.tasks
            guard let t = tasks.first(where: { $0.id == needle })
                    ?? tasks.first(where: { $0.id.contains(needle) }) else {
                FileHandle.standardError.write("jump: no match for \(needle)\n".data(using: .utf8)!)
                exit(2)
            }
            FileHandle.standardError.write(
                "jump: \(t.id) → \(t.jumpURL?.absoluteString ?? "(app only)")\n".data(using: .utf8)!)
            TaskStore.shared.jump(to: t)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { exit(0) }
        }
    }

    // MARK: - Island

    private func setupIsland() {
        let root = IslandRootView()
        IslandCoordinator.shared.onResize = { expanded in
            self.resize(expanded: expanded)
        }
        let host = NSHostingView(rootView: root)
        host.wantsLayer = true
        host.layer?.backgroundColor = .clear
        // Let SwiftUI size itself from the frame we give it, not from its ideal size.
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = true
        host.autoresizingMask = [.width, .height]

        // Do NOT install the hosting view as the panel's contentView. When it is the
        // content view, AppKit and SwiftUI both own the window's constraint pass, and
        // resizing the panel during a SwiftUI safe-area invalidation throws
        // "needs another Update Constraints in Window pass". A dumb container view
        // between them breaks that feedback loop.
        let container = NSView(frame: NSRect(origin: .zero, size: collapsedSize))
        container.autoresizesSubviews = true
        host.frame = container.bounds
        container.addSubview(host)

        let panel = IslandPanel(contentRect: NSRect(origin: .zero, size: collapsedSize))
        panel.contentView = container
        panel.setContentSize(collapsedSize)
        panel.orderFrontRegardless()

        self.panel = panel
        self.hosting = host
        position(expanded: false, animated: false)

        // The expanded height depends on how many rows exist. Tasks arrive asynchronously
        // after launch, so re-fit the panel whenever the visible row count changes while
        // it is open — otherwise the island would freeze at its empty-state height.
        TaskStore.shared.$tasks
            .map { _ in IslandCoordinator.shared.expandedHeight() }
            .removeDuplicates()
            .debounce(for: .milliseconds(180), scheduler: RunLoop.main)
            .sink { [weak self] target in
                guard let self, IslandCoordinator.shared.expanded, let panel = self.panel else { return }
                // Expanding already sized the window to this value. Re-animating to
                // the same height interrupts the opening animation with a no-op
                // frame change, which is what made the first moment feel stuttery.
                guard abs(panel.frame.height - target) > 0.5 else { return }
                self.resize(expanded: true)
            }
            .store(in: &cancellables)

        if CommandLine.arguments.contains("--expanded") {
            IslandCoordinator.shared.expanded = true
            resize(expanded: true)
        }
    }

    private func position(expanded: Bool, animated: Bool) {
        guard let panel, let screen = NSScreen.main else { return }
        var size = expanded
            ? NSSize(width: expandedSize.width,
                     height: min(expandedSize.height, IslandCoordinator.shared.expandedHeight()))
            : collapsedSize
        if ScreenMetrics.hasNotch, panel.hasShadow != expanded {
            // A window shadow over the menu bar reads as a grey halo around the
            // pill, which is exactly what makes it look "not as black as the notch".
            // Only touch it on change: toggling invalidates the window's shape mask,
            // and doing that on every fit while the panel is animating shows up as a
            // one-frame flicker.
            panel.hasShadow = expanded
        }
        // Centre horizontally on the screen that holds the menu bar. When the display
        // has a notch the window starts at the very top and grows out of the cutout.
        let x = screen.frame.midX - size.width / 2
        // Both states hang from the physical top edge when fused: the expanded panel
        // is the notch widening downward, and its menu-bar-height top strip carries
        // the header either side of the cutout. Dropping below the menu bar instead
        // reads as a detached card.
        let y = ScreenMetrics.topEdge() - size.height

        var frame = panel.frame
        frame.origin = NSPoint(x: x, y: y)
        frame.size = size

        if animated {
            // Short and eased: the panel is the only thing animating (SwiftUI just
            // fades its content), so 0.22s reads as instant without snapping.
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.9, 0.3, 1.0)
                ctx.allowsImplicitAnimation = true
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    private func resize(expanded: Bool) {
        position(expanded: expanded, animated: true)
    }

    @objc private func screenChanged() {
        position(expanded: (panel?.frame.width ?? 0) > collapsedSize.width + 10, animated: false)
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "circle.hexagongrid.fill",
                                   accessibilityDescription: "AI Compass")
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "展开 / 收起面板", action: #selector(toggleIsland), keyEquivalent: "t").target = self
        menu.addItem(withTitle: "刷新任务", action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 AI Compass", action: #selector(quit), keyEquivalent: "q").target = self
        item.menu = menu
        statusItem = item
    }

    @objc private func refresh() { TaskStore.shared.scan() }

    @objc private func toggleIsland() { IslandCoordinator.shared.toggle() }

    @objc private func showSettings() {
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() { NSApp.terminate(nil) }

}
