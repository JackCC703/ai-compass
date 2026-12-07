import SwiftUI
import AppKit

/// One task row. Hover reveals the actions; the row itself is the jump target.
struct TaskRow: View {
    let task: AITask
    var onJump: () -> Void
    var dimmed: Bool = false

    @State private var hover = false
    @ObservedObject private var state = StateStore.shared

    var body: some View {
        HStack(spacing: 9) {
            StatusDot(status: task.status, pulsing: true)
                .frame(width: 10)

            ProviderGlyph(provider: task.provider, size: 14)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(task.title)
                        .font(T.title(11.5, .medium))
                        .foregroundStyle(dimmed ? T.secondary : T.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if task.isWindowLevel {
                        Image(systemName: "rectangle.on.rectangle")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(T.tertiary)
                            .help("窗口级识别：该应用没有本地会话数据")
                    }
                }
                HStack(spacing: 5) {
                    Text(task.provider.shortName)
                    if let d = task.statusDetail, task.status != .completed {
                        Text("·")
                        Text(d).lineLimit(1)
                    } else {
                        Text("·")
                        Text(Fmt.ago(task.lastActivity))
                    }
                }
                .font(.system(size: 9.5, weight: .regular))
                .foregroundStyle(statusTint)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            if hover {
                HStack(spacing: 2) {
                    Menu {
                        Button("隐藏此项") { state.hide(task.id) }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(T.secondary)
                            .frame(width: 18, height: 18)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 20)

                    IconButton(symbol: "arrow.up.forward.app", help: "打开会话", tint: T.secondary) {
                        onJump()
                    }
                }
                .transition(.opacity)
            } else {
                Text(Fmt.ago(task.lastActivity))
                    .font(T.mono(9))
                    .foregroundStyle(T.tertiary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(hover ? 0.075 : 0))
        )
        .onHover { h in
            withAnimation(.easeOut(duration: 0.12)) { hover = h }
        }
        .onTapGesture(perform: onJump)
        .opacity(dimmed ? 0.66 : 1)
    }

    private var statusTint: Color {
        switch task.status {
        case .failed:     return TaskStatus.failed.color.opacity(0.92)
        case .needsInput: return TaskStatus.needsInput.color.opacity(0.95)
        default:          return T.tertiary
        }
    }
}
