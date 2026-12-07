import SwiftUI

/// The collapsed island: one line that answers "what needs me right now?".
///
/// Deliberately narrow and dense. A Dynamic Island is a glance, not a dashboard —
/// the expanded surface is where detail lives.
struct CollapsedIslandView: View {
    @ObservedObject var store: TaskStore
    @Binding var hovering: Bool

    var body: some View {
        if ScreenMetrics.hasNotch {
            fusedBody
        } else {
            floatingBody
        }
    }

    /// Fused with the notch: the physical cutout hides anything drawn in the middle
    /// of the pill, so content lives in the two narrow shoulders beside it — a
    /// status dot plus the count of the most urgent category, and the chevron.
    @ViewBuilder private var fusedBody: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                Circle()
                    .fill(leaderColor)
                    .frame(width: 6, height: 6)
                    .shadow(color: leaderColor.opacity(0.7), radius: 3)
                if let m = topMetric {
                    Text("\(m.n)")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(m.color)
                }
            }
            .padding(.leading, 7)

            Spacer(minLength: 0)

            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Color.white.opacity(hovering ? 0.75 : 0.45))
                .rotationEffect(.degrees(hovering ? 180 : 0))
                .padding(.trailing, 7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: ScreenMetrics.topInset)
    }

    private var topMetric: (n: Int, color: Color)? {
        let c = store.counts
        if c.failed > 0 { return (c.failed, TaskStatus.failed.color) }
        if c.needsInput > 0 { return (c.needsInput, TaskStatus.needsInput.color) }
        if c.running > 0 { return (c.running, TaskStatus.running.color) }
        return nil
    }

    @ViewBuilder private var floatingBody: some View {
        let c = store.counts
        HStack(spacing: 9) {
            Circle()
                .fill(leaderColor)
                .frame(width: 6.5, height: 6.5)
                .shadow(color: leaderColor.opacity(0.8), radius: 4)

            if c.running == 0 && c.needsInput == 0 && c.failed == 0 {
                Text("全部就绪")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(T.secondary)
            } else {
                HStack(spacing: 7) {
                    if c.needsInput > 0 { metric(c.needsInput, "待确认", TaskStatus.needsInput.color) }
                    if c.failed > 0     { metric(c.failed, "异常", TaskStatus.failed.color) }
                    if c.running > 0    { metric(c.running, "运行中", TaskStatus.running.color) }
                }
            }

            Spacer(minLength: 2)

            HStack(spacing: 5) {
                ForEach(activeProviders, id: \.self) { p in
                    ProviderGlyph(provider: p, size: 12)
                }
            }

            Image(systemName: "chevron.down")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(T.tertiary)
                .rotationEffect(.degrees(hovering ? 180 : 0))
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hovering)
        }
        .padding(.horizontal, 13)
        .frame(height: 30)
        .frame(maxWidth: .infinity)
    }

    /// Number and label share the status hue, but the number carries the weight.
    private func metric(_ n: Int, _ label: String, _ color: Color) -> some View {
        HStack(spacing: 3.5) {
            Text("\(n)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(T.secondary)
        }
    }

    private var leaderColor: Color {
        let c = store.counts
        if c.failed > 0 { return TaskStatus.failed.color }
        if c.needsInput > 0 { return TaskStatus.needsInput.color }
        if c.running > 0 { return TaskStatus.running.color }
        return Color(hex: 0x30D158)
    }

    private var activeProviders: [AIProvider] {
        let live = Set(store.tasks.filter {
            $0.status == .running || $0.status == .needsInput || $0.status == .failed
        }.map(\.provider))
        return AIProvider.allCases.filter { live.contains($0) }
    }
}
