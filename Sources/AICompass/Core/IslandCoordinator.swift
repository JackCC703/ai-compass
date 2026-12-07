import SwiftUI

/// Single source of truth for the island's expansion. The panel window, the status
/// menu and the SwiftUI tree all read and write this object, so there is no duplicated
/// state and no way for the window size to disagree with the rendered content.
final class IslandCoordinator: ObservableObject {
    static let shared = IslandCoordinator()

    @Published var expanded: Bool = false

    var onResize: ((Bool) -> Void)?

    /// Height of the expanded panel, derived from how many rows are actually visible.
    /// Driving this from a count rather than from SwiftUI measurement keeps the window
    /// sizing pass deterministic — measuring inside the view would let SwiftUI and
    /// AppKit fight over constraints again.
    func expandedHeight() -> CGFloat {
        let rows = TaskStore.shared.visibleRowEstimate
        // Fused with the notch the header lives inside the menu-bar strip, so it
        // costs exactly that strip's height instead of its own 44pt row.
        let header: CGFloat = ScreenMetrics.hasNotch ? ScreenMetrics.topInset : 44
        let rowHeight: CGFloat = 46
        let sectionLabel: CGFloat = 22     // "最近完成" divider row
        let chrome: CGFloat = 40           // list padding + bottom shadow inset
        return header + sectionLabel + CGFloat(rows) * rowHeight + chrome
    }

    func set(_ value: Bool) {
        guard expanded != value else { return }
        // The AppKit frame animation is the motion the user actually sees. Matching
        // SwiftUI to a shorter, non-springy curve keeps the content in lockstep
        // instead of overshooting past the window edge that is still growing.
        withAnimation(.easeOut(duration: value ? 0.16 : 0.12)) {
            expanded = value
        }
        onResize?(value)
    }

    func toggle() { set(!expanded) }
}
