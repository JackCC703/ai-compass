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
        startHoverTracking()

        // The expanded height depends on how many rows exist. Tasks arrive asynchronously
        // after launch, so re-fit the panel whenever the visible row count changes while
        // it is open — otherwise the island would freeze at its empty-state height.
        TaskStore.shared.$tasks
            .map { _ in IslandCoordinator.shared.expandedHeight() }
            .removeDuplicates()
            .debounce(for: .milliseconds(180), scheduler: RunLoop.main)
            .sink { [weak self] target in
                guard let self, IslandCoordinator.shared.expanded, self.panel != nil else { return }
                // Compare against the height we asked for, not `panel.frame`: during the
                // opening animation the frame is still somewhere between the two sizes,
                // so comparing it to the target always looked like a mismatch and fired
                // a second resize that restarted the animation mid-way.
                guard abs(self.lastAppliedHeight - target) > 0.5 else { return }
                self.resize(expanded: true)
            }
            .store(in: &cancellables)

        if CommandLine.arguments.contains("--expanded") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                IslandCoordinator.shared.set(true)
            }
        }
    }

    // MARK: - Hover

    /// Where the pill sits once collapsed. Kept apart from `panel.frame` because the
    /// frame is mid-animation for 0.22s after every collapse, and during the shrink it
    /// still covers the spot the pointer is parked on (the chevron's old position).
    private var collapsedRect: NSRect = .zero
    private var hoverPoll: Timer?
    private var hoverCooldownUntil: Date = .distantPast
    private var hoverWasInside = false
    private var lastPoint: NSPoint = .zero
    private var lastPointAt: Date = .distantPast
    private var settledSince: Date?
    /// Set once the pointer has been inside an open panel. The island only closes
    /// itself after a visit — opened from the status-bar menu with the pointer left
    /// elsewhere, it has no business disappearing under the user.
    private var expandedWasVisited = false
    private var expandedLeftAt: Date?

    /// Pointer speed at or below which a hover counts as deliberate. A cursor crossing
    /// the island on its way somewhere else is doing 1000+ pt/s; one the user meant to
    /// put there has come to rest.
    private static let restingSpeed: CGFloat = 420
    /// Only a floor: a resting pointer is already the signal, this just keeps a single
    /// lucky sample from opening the panel.
    private static let settleDwell: TimeInterval = 0.05
    /// How long the pointer has to stay away before the panel folds back into the notch.
    /// Short enough to feel automatic, long enough to survive a hand crossing the corner
    /// on its way to the menu bar.
    private static let leaveDwell: TimeInterval = 0.4
    private let hoverCooldown: TimeInterval = 0.35

    /// Opens the island by polling the pointer instead of listening to SwiftUI's
    /// `.onHover`.
    ///
    /// `.onHover` is backed by an NSTrackingArea that AppKit does not re-evaluate when
    /// the window is resized under a stationary pointer. After a collapse the tracking
    /// state stayed "inside" although the window had shrunk away from the cursor, so the
    /// next real entry produced no event at all and only a later exit reset it — one
    /// hover silently ignored, the one after it fine. Polling `NSEvent.mouseLocation`
    /// against the pill rect has no state to go stale, and works the same whether the
    /// app is frontmost or not.
    private func startHoverTracking() {
        // 60 Hz: a 50 Hz timer quantised the old dwell into a visible pause, and the
        // cost of a rect test 60 times a second is nothing.
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.pollHover()
        }
        // .common so the poll keeps running while a menu or a drag tracks the mouse.
        RunLoop.main.add(timer, forMode: .common)
        hoverPoll = timer
    }

    private func pollHover() {
        // Sample first, unconditionally: a pointer position left over from before the
        // panel opened would otherwise read as a huge speed on the first sample after.
        let now = Date()
        let point = NSEvent.mouseLocation
        let dt = now.timeIntervalSince(lastPointAt)
        let speed = dt > 0
            ? hypot(point.x - lastPoint.x, point.y - lastPoint.y) / CGFloat(dt)
            : 0
        lastPoint = point
        lastPointAt = now

        if IslandCoordinator.shared.expanded {
            settledSince = nil
            pollExpanded(pointer: point, now: now)
            return
        }
        expandedWasVisited = false
        expandedLeftAt = nil

        guard collapsedRect != .zero else {
            settledSince = nil
            return
        }
        // 2pt of grace: the pill is only as tall as the menu bar, and a hand is not
        // pixel-accurate at the top edge of the screen.
        let inside = collapsedRect.insetBy(dx: -2, dy: -2).contains(point)

        if inside != hoverWasInside {
            hoverWasInside = inside
        }

        guard inside, now >= hoverCooldownUntil, speed <= Self.restingSpeed else {
            settledSince = nil
            return
        }
        guard let since = settledSince else {
            settledSince = now
            return
        }
        if now.timeIntervalSince(since) >= Self.settleDwell {
            settledSince = nil
            IslandCoordinator.shared.set(true)
        }
    }

    /// Folds an open panel back into the notch once the pointer has visited it and left.
    ///
    /// The panel is a top-edge strip, so "leaving" is most often a move down into the
    /// app behind it — exactly the gesture that used to require finding the chevron.
    private func pollExpanded(pointer: NSPoint, now: Date) {
        guard let panel else { return }
        // 4pt of slack: the bottom edge is where rounding and the shadow live, and a
        // hand aiming at the row above it should not read as a departure.
        let inside = panel.frame.insetBy(dx: -4, dy: -4).contains(pointer)
            // Menus the panel opens hang outside its frame; so does the settings
            // window. Treat our own windows as part of the island so using them does
            // not fold the panel away mid-interaction.
            || NSApp.windows.contains { $0.isVisible && $0.frame.contains(pointer) }

        if inside {
            expandedWasVisited = true
            expandedLeftAt = nil
            return
        }
        guard expandedWasVisited else { return }
        guard let leftAt = expandedLeftAt else {
            expandedLeftAt = now
            return
        }
        if now.timeIntervalSince(leftAt) >= Self.leaveDwell {
            expandedLeftAt = nil
            IslandCoordinator.shared.set(false)
        }
    }

    // MARK: - Window motion

    private var springLink: Timer?
    private var springLast: CFTimeInterval = 0
    private var springTarget: NSRect = .zero
    /// Position and velocity of x, y, width, height. Kept per component rather than as
    /// a single 0…1 progress so the spring can be re-targeted mid-flight without the
    /// frame jumping: a new destination only changes where the mass is pulled.
    private var springPos: [CGFloat] = [0, 0, 0, 0]
    private var springVel: [CGFloat] = [0, 0, 0, 0]
    private var springOmega: CGFloat = 0
    private var springZeta: CGFloat = 1

    /// Drives the panel's frame along a real damped spring, integrated one display
    /// refresh at a time.
    ///
    /// `NSAnimationContext` only takes a bezier, and a bezier short enough to feel
    /// responsive covers 70% of the distance in the first 100 ms — that is the "pops
    /// out" read. A spring keeps the surface's mass: it accelerates out of the notch,
    /// carries speed through the middle and settles into the bottom edge. Integrating
    /// it ourselves (instead of sampling a closed-form curve) also means an interrupted
    /// animation keeps its velocity instead of restarting from a standstill.
    private func animateWindow(to target: NSRect, expanded: Bool) {
        guard let panel else { return }

        // The curve follows the direction of travel we are heading in now, so a close
        // that turns back into an open mid-flight gets the opening spring.
        //
        // Closing used to run at 0.28s against the open's 0.40s, which read as the panel
        // being yanked away rather than put back: at critical damping it settles ~40%
        // sooner than the opening spring does at ζ 0.86. 0.36 keeps the close a touch
        // more decisive than the open without the mismatch.
        springOmega = CGFloat(2 * Double.pi / (expanded ? 0.40 : 0.36))
        springZeta = expanded ? 0.86 : 1.0

        if springLink != nil {
            // Re-target in place. Tasks scanning in right after launch change the final
            // height, and the pointer can close the panel mid-open; restarting the
            // spring from the current frame would drop its velocity and show as a hitch.
            springTarget = target
            return
        }

        let from = panel.frame
        // Nothing to animate: already sized to this value (e.g. a re-fit to the same height).
        if abs(target.height - from.height) < 0.5,
           abs(target.width - from.width) < 0.5,
           abs(target.origin.y - from.origin.y) < 0.5 {
            panel.setFrame(snappedToGrid(target), display: true)
            hosting?.layoutSubtreeIfNeeded()
            return
        }

        springPos = [from.origin.x, from.origin.y, from.width, from.height]
        springVel = [0, 0, 0, 0]
        springTarget = target
        springLast = CACurrentMediaTime()

        // A CADisplayLink is tied to the app's own rendering and stops firing while the
        // app is in the background — which is exactly where this panel spends its life.
        // A timer with the clock read inside each tick works in every state.
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.stepSpring()
        }
        RunLoop.main.add(timer, forMode: .common)
        springLink = timer
    }

    private func stepSpring() {
        guard let panel, let link = springLink else { return }
        let now = CACurrentMediaTime()
        // If the main thread was busy (a scan landing, the panel's own first layout) the
        // next tick can be late. Advancing the spring by the whole gap would teleport it
        // — precisely the jump that makes an animation read as "pops out". Capping the
        // step at one 30 Hz frame turns a stall into a barely noticeable slow-down
        // instead of a skip.
        let advance = min(max(now - springLast, 0), 1.0 / 30.0)
        springLast = now

        // Sub-step so the integration stays accurate regardless of tick spacing.
        var remaining = advance
        while remaining > 0 {
            let h = CGFloat(min(remaining, 1.0 / 120.0))
            integrate(h)
            remaining -= Double(h)
        }

        if settled() {
            panel.setFrame(snappedToGrid(springTarget), display: true)
            hosting?.layoutSubtreeIfNeeded()
            link.invalidate()
            springLink = nil
            return
        }

        var f = NSRect.zero
        f.origin.x = springPos[0]
        f.origin.y = springPos[1]
        f.size.width = springPos[2]
        f.size.height = springPos[3]
        panel.setFrame(snappedToGrid(f), display: true)
        // SwiftUI lays the hosted content out one display tick behind the window: right
        // after `setFrame(display:)` the hosting view still reports `needsLayout`. Left
        // alone, the glass is painted at the previous frame's size while the window is
        // already at the new one. Forcing the pass keeps the two in step within the tick.
        hosting?.layoutSubtreeIfNeeded()
    }

    /// Snaps a spring frame onto whole points with its top edge pinned.
    ///
    /// The spring hands back fractional x/y/w/h. The WindowServer rounds a window's
    /// origin and size separately, so a fractional height can put the top edge up to a
    /// pixel short of the screen's top — a hairline of wallpaper along the menu bar that
    /// only exists while the panel is animating and never at rest, because the settled
    /// frame is already integral. Rounding the size first and deriving y from the pinned
    /// top makes the top edge exact on every tick; the cost is at most half a point of
    /// width/height per frame, far below what the eye can track.
    private func snappedToGrid(_ f: NSRect) -> NSRect {
        var r = f
        r.size.width = f.width.rounded()
        r.size.height = f.height.rounded()
        r.origin.y = ScreenMetrics.topEdge() - r.size.height
        let midX = NSScreen.main?.frame.midX ?? (f.origin.x + f.width / 2)
        r.origin.x = midX - r.size.width / 2
        return r
    }

    /// Semi-implicit Euler on `x'' = -ω²(x - target) - 2ζω·x'`, per frame component.
    private func integrate(_ dt: CGFloat) {
        let k = springOmega * springOmega
        let c = 2 * springZeta * springOmega
        let target = [springTarget.origin.x, springTarget.origin.y,
                      springTarget.width, springTarget.height]
        for i in 0..<4 {
            let accel = -k * (springPos[i] - target[i]) - c * springVel[i]
            springVel[i] += accel * dt
            springPos[i] += springVel[i] * dt
        }
    }

    private func settled() -> Bool {
        let target = [springTarget.origin.x, springTarget.origin.y,
                      springTarget.width, springTarget.height]
        for i in 0..<4 {
            if abs(springPos[i] - target[i]) > 0.4 { return false }
            if abs(springVel[i]) > 6 { return false }
        }
        return true
    }

    private func position(expanded: Bool, animated: Bool) {
        guard let panel, let screen = NSScreen.main else { return }
        let size = expanded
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
            animateWindow(to: frame, expanded: expanded)
        } else {
            springLink?.invalidate()
            springLink = nil
            panel.setFrame(frame, display: true)
        }
        if !expanded { collapsedRect = frame }
        lastAppliedHeight = size.height
    }

    private func resize(expanded: Bool) {
        // After a collapse, ignore the pointer for the length of the shrink: the pill
        // is still sliding away from under the cursor, and the user got there on
        // purpose to close the panel, not to reopen it.
        if !expanded { hoverCooldownUntil = Date().addingTimeInterval(hoverCooldown) }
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
