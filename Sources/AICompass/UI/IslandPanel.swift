import SwiftUI
import AppKit

/// The floating island window.
///
/// The window itself is a borderless, non-activating `NSPanel` that floats above normal
/// windows and joins all Spaces. The *content* is a SwiftUI tree whose height is driven
/// by an explicit `expansion` state — not by the hover hack many of these demos use —
/// so the collapse/expand animation is real, is interruptible, and doesn't fight AppKit
/// hit-testing.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }      // needed for menus inside
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        becomesKeyOnlyIfNeeded = true
    }
}
