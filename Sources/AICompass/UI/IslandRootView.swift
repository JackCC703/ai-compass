import SwiftUI
import AppKit

/// Root view of the island. Expansion state lives in `IslandCoordinator` so the
/// window, the menu bar item and the view never disagree.
struct IslandRootView: View {
    @ObservedObject var store = TaskStore.shared
    @ObservedObject var coord = IslandCoordinator.shared

    @State private var hovering = false
    @State private var hoverWork: DispatchWorkItem?

    var body: some View {
        Group {
            if coord.expanded {
                ExpandedIslandView(store: store,
                                   onJump: jump, onCollapse: { coord.set(false) })
                    .islandGlass(expanded: true)
                    // Opacity only. The window frame animation already makes the
                    // panel grow out of the notch; a scale on top of it moved the
                    // text independently of the glass and read as jitter.
                    .transition(.opacity)
            } else {
                CollapsedIslandView(store: store, hovering: $hovering)
                    .islandGlass(expanded: false)
                    .contentShape(Rectangle())
                    .onTapGesture { coord.set(true) }
            }
        }
        // No top inset when fused with the notch: the glass has to touch the
        // physical top edge in both states, otherwise the fusion reads as a gap.
        // Side and bottom insets give the window shadow somewhere to live.
        .padding(edgeInsets)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onHover { inside in
            hovering = inside
            hoverWork?.cancel()
            guard inside, !coord.expanded else { return }
            // Short dwell: just long enough that a cursor sweeping past the top edge
            // does not open the panel, short enough that a deliberate hover feels
            // immediate. A longer dwell read as the island being unresponsive.
            let work = DispatchWorkItem { coord.set(true) }
            hoverWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverDwell, execute: work)
        }
        .onExitCommand { coord.set(false) }
    }

    private static let hoverDwell: Double = 0.12

    /// Fused to the notch the glass must touch the physical top edge; side and
    /// bottom keep 6pt so the window shadow has room. On a plain display the
    /// island floats and keeps the symmetric inset.
    private var edgeInsets: EdgeInsets {
        if !ScreenMetrics.hasNotch {
            return EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        }
        return coord.expanded
            ? EdgeInsets(top: 0, leading: 6, bottom: 6, trailing: 6)
            : EdgeInsets()
    }

    private func jump(_ task: AITask) {
        store.jump(to: task)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { coord.set(false) }
    }
}
