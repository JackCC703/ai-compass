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
        // Deliberately NOT inside `withAnimation`: that animated the layout as well, so
        // the glass had its own 0.26s curve alongside the window's spring and trailed it
        // by up to 30pt at the start — the window was already at the screen's top edge
        // while the black surface was still a smaller rect centred inside it, which read
        // as a hairline seam along the menu bar. The window frame is the motion; only the
        // content fades, and each transition carries its own animation.
        expanded = value
        onResize?(value)
    }

    func toggle() { set(!expanded) }
}
