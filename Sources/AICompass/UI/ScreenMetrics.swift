import AppKit

/// What the hardware gives us: on a notched MacBook the menu bar is taller
/// (`safeAreaInsets.top`) and there is a physical camera cutout in the middle.
/// The island grows out of that cutout instead of floating below the menu bar.
enum ScreenMetrics {
    static var screen: NSScreen {
        NSScreen.main ?? NSScreen.screens.first!
    }

    /// Height of the menu bar strip / notch. Zero on a display without a notch.
    static var topInset: CGFloat { screen.safeAreaInsets.top }

    /// Width of the camera cutout: the gap between the two auxiliary menu-bar areas.
    static var notchWidth: CGFloat {
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return 0 }
        return max(0, right.minX - left.maxX)
    }

    /// True when there is a real cutout to fuse with. External displays report a
    /// plain menu bar, and there the island keeps its old floating position.
    static var hasNotch: Bool { topInset > 0 && notchWidth > 0 }

    /// Content inside the expanded panel must clear the menu bar strip.
    static var contentTopInset: CGFloat { hasNotch ? topInset : 0 }

    /// Collapsed pill: the notch rectangle plus a narrow shoulder on each side
    /// for a status dot and a chevron. Height equals the menu strip exactly, so
    /// the bottom edge lines up with the physical cutout instead of spilling
    /// into the window content below.
    static var collapsedSize: NSSize {
        hasNotch
            ? NSSize(width: notchWidth + 64, height: topInset)
            : NSSize(width: 306, height: 42)
    }

    /// Top edge of the window: the physical top of the display when fused,
    /// otherwise just under the menu bar.
    static func topEdge() -> CGFloat {
        hasNotch ? screen.frame.maxY : screen.visibleFrame.maxY - 2
    }
}
