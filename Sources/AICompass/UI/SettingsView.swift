import SwiftUI

/// Minimal settings surface. Everything configurable today is a single action:
/// bring back tasks the user hid from the island list.
struct SettingsView: View {
    @ObservedObject private var state = StateStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "circle.hexagongrid.fill")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Color(hex: 0x5E5CE6))
                VStack(alignment: .leading, spacing: 1) {
                    Text("AI Compass")
                        .font(.system(size: 14, weight: .semibold))
                    Text("本机 AI 会话的顶部悬浮面板")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("隐藏的任务")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(state.hidden.isEmpty
                     ? "没有隐藏的任务。"
                     : "已隐藏 \(state.hidden.count) 项。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Button("全部恢复显示") {
                    for id in state.hidden { state.unhide(id) }
                    TaskStore.shared.scan()
                }
                .disabled(state.hidden.isEmpty)
            }

            Divider()

            Text("ChatGPT / Gemini 只能读到窗口标题，需要系统设置里授予「屏幕录制」权限。")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
