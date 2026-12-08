import SwiftUI
import AppKit

/// Root view of the island. Expansion state lives in `IslandCoordinator` so the
/// window, the menu bar item and the view never disagree.
struct IslandRootView: View {
    @ObservedObject var store = TaskStore.shared
    @ObservedObject var coord = IslandCoordinator.shared

    @State private var hovering = false

    var body: some View {
        // A ZStack (rather than a bare Group) so the container itself is one stable
        // node: the glass is applied to it once and never belongs to either branch.
        ZStack(alignment: .top) {
            if coord.expanded {
                ExpandedIslandView(store: store,
                                   onJump: jump, onCollapse: { coord.set(false) })
                    // Opacity only, and carrying its own animation: the coordinator no
                    // longer wraps the state change in `withAnimation`, because that also
                    // animated the glass's layout and made it lag the window. A tint of
                    // delay lets the surface lead and the content materialise into it.
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.26).delay(0.04)),
                        removal: .opacity.animation(.easeOut(duration: 0.16))))
            } else {
                CollapsedIslandView(store: store, hovering: $hovering)
                    .contentShape(Rectangle())
                    .onTapGesture { coord.set(true) }
                    // Clears out fast on the way open. The expanded header lives in
                    // the same menu-bar strip as the pill's text, and letting the old
                    // one fade over the full 0.26s smears the two together.
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.16)),
                        removal: .opacity.animation(.easeOut(duration: 0.08))))
            }
        }
        // The glass sits OUTSIDE the state swap on purpose. Applied inside the branch
        // it was part of the opacity transition, so for the first ~250 ms after the
        // window had already grown the whole surface was still transparent — the
        // wallpaper flashed through the island's silhouette, then the black faded in.
        // Here the surface is opaque from the first frame the window moves; only the
        // content materialises into it.
        .islandGlass(expanded: coord.expanded)
        // No top inset when fused with the notch: the glass has to touch the
        // physical top edge in both states, otherwise the fusion reads as a gap.
        // Side and bottom insets give the window shadow somewhere to live.
        .padding(edgeInsets)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Chevron hint only. Opening is driven by `AppDelegate.pollHover`: SwiftUI's
        // `.onHover` tracks through an NSTrackingArea that keeps believing the pointer
        // is inside after the window shrinks away from it, so the first hover after a
        // collapse was swallowed and the next one worked again.
        .onHover { hovering = $0 }
        .onExitCommand { coord.set(false) }
    }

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
