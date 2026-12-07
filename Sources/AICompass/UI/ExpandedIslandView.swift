import SwiftUI

/// Expanded island: the attention list (running / blocked / failed) followed by
/// recently completed sessions.
struct ExpandedIslandView: View {
    @ObservedObject var store: TaskStore
    var onJump: (AITask) -> Void
    var onCollapse: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.18)
            LivePane(store: store, onJump: onJump)
                // Fill whatever height the panel gives us. A fixed height here would
                // overflow the panel when few rows are visible and clip the header.
                .frame(maxHeight: .infinity)
            if store.tasks.isEmpty {
                emptyState
            }
        }
        .frame(width: 460)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Header placement differs by hardware. Fused with the notch, the top strip of
    /// the panel is exactly the menu-bar height and the physical cutout sits in its
    /// middle, so the two halves of the header move into the shoulders beside it —
    /// that strip is otherwise just an empty black band. Without a notch the island
    /// floats, nothing is hidden, and the header stays on one line.
    @ViewBuilder private var header: some View {
        if ScreenMetrics.hasNotch {
            HStack(spacing: 0) {
                summary
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                // The camera cutout: never draw under it, and keep it centred.
                Color.clear.frame(width: ScreenMetrics.notchWidth)
                controls
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 12)
            }
            .frame(height: ScreenMetrics.topInset)
        } else {
            HStack(spacing: 8) {
                summary
                Spacer()
                controls
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
    }

    /// The most urgent category, same priority order as the collapsed pill — a failed
    /// session is not "running", so the label has to name what it actually counts.
    private var summary: some View {
        let c = store.counts
        let (n, label, color): (Int, String, Color) =
            c.failed > 0    ? (c.failed, "异常", TaskStatus.failed.color)
          : c.needsInput > 0 ? (c.needsInput, "待确认", TaskStatus.needsInput.color)
          : c.running > 0   ? (c.running, "运行中", TaskStatus.running.color)
          : (0, "全部就绪", Color(hex: 0x30D158))

        return HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 5.5, height: 5.5)
            Text(n > 0 ? "\(n) \(label)" : label)
                .font(T.title(11, .semibold))
                .foregroundStyle(n > 0 ? T.primary : T.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if store.isScanning {
                ProgressView().controlSize(.mini).scaleEffect(0.6).frame(width: 12, height: 12)
            }
            if let t = store.lastScan {
                Text(Fmt.ago(t))
                    .font(T.mono(9.5))
                    .foregroundStyle(T.tertiary)
                    .lineLimit(1)
                    .fixedSize()
            }
            IconButton(symbol: "arrow.clockwise", help: "立即刷新") { store.scan() }
            IconButton(symbol: "chevron.up", help: "收起") { onCollapse() }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "moon.stars")
                .font(.system(size: 18, weight: .light))
            Text("没有正在进行的 AI 任务")
                .font(T.title(11.5, .medium))
        }
        .foregroundStyle(T.tertiary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

// MARK: - Live pane

private struct LivePane: View {
    @ObservedObject var store: TaskStore
    var onJump: (AITask) -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 2) {
                let attention = store.attention
                if attention.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle")
                            .foregroundStyle(TaskStatus.running.color)
                        Text("所有任务都已完成")
                            .font(T.title(11.5))
                            .foregroundStyle(T.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 16)
                } else {
                    ForEach(attention) { task in
                        TaskRow(task: task, onJump: { onJump(task) })
                    }
                }

                let done = store.tasks.filter { $0.status == .completed }.prefix(4)
                if !done.isEmpty {
                    Text("最近完成")
                        .font(T.title(9.5, .semibold))
                        .foregroundStyle(T.tertiary)
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 3)
                    ForEach(Array(done)) { task in
                        TaskRow(task: task, onJump: { onJump(task) }, dimmed: true)
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }
}
