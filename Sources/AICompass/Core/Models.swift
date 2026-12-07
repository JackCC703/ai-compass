import SwiftUI
import AppKit

// MARK: - Provider

enum AIProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case claudeCode
    case codex
    case chatGPT
    case gemini

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex:      return "Codex"
        case .chatGPT:    return "ChatGPT"
        case .gemini:     return "Gemini"
        }
    }

    var shortName: String {
        switch self {
        case .claudeCode: return "Claude"
        case .codex:      return "Codex"
        case .chatGPT:    return "ChatGPT"
        case .gemini:     return "Gemini"
        }
    }

    /// Brand-ish accent, tuned to stay readable on both light and dark glass.
    var accent: Color {
        switch self {
        case .claudeCode: return Color(hex: 0xD97757)
        case .codex:      return Color(hex: 0x9AA0A6)
        case .chatGPT:    return Color(hex: 0x10A37F)
        case .gemini:     return Color(hex: 0x4C8DF6)
        }
    }

    var glyph: String {
        switch self {
        case .claudeCode: return "asterisk"
        case .codex:      return "terminal"
        case .chatGPT:    return "circle.hexagongrid.fill"
        case .gemini:     return "sparkle"
        }
    }

    /// Providers backed by a real local session store (deep integration).
    var hasNativeSessions: Bool {
        self == .claudeCode || self == .codex
    }

    /// The app a jump lands in. Deep links hand the session over, the bundle id
    /// guarantees the window actually comes forward — Electron handlers routinely
    /// route the URL without raising the app.
    var jumpBundleID: String {
        switch self {
        case .claudeCode: return "com.anthropic.claude-code"
        case .codex:      return "com.openai.codex"
        case .chatGPT:    return "com.openai.codex"
        case .gemini:     return "com.google.GeminiMacOS"
        }
    }
}

// MARK: - Status

enum TaskStatus: String, Codable, Sendable {
    case running       // 运行中
    case needsInput    // 等待确认 / 输入
    case completed     // 已完成
    case failed        // 执行异常

    var label: String {
        switch self {
        case .running:    return "运行中"
        case .needsInput: return "等待确认"
        case .completed:  return "已完成"
        case .failed:     return "异常"
        }
    }

    var color: Color {
        switch self {
        case .running:    return Color(hex: 0x30D158)
        case .needsInput: return Color(hex: 0xFF9F0A)
        case .completed:  return Color(hex: 0x8E8E93)
        case .failed:     return Color(hex: 0xFF453A)
        }
    }

    /// Higher = more attention-worthy. Used for sorting and for the collapsed summary.
    var priority: Int {
        switch self {
        case .needsInput: return 4
        case .failed:     return 3
        case .running:    return 2
        case .completed:  return 1
        }
    }
}

// MARK: - Task

struct AITask: Identifiable, Equatable, Sendable {
    let id: String                 // "<provider>:<nativeID>"
    let provider: AIProvider
    let nativeID: String
    var title: String
    var projectPath: String?
    var status: TaskStatus
    var statusDetail: String?
    var lastActivity: Date
    var startedAt: Date
    var jumpURL: URL?
    var isAlive: Bool = true
    var model: String?
    var tokens: Int?
    /// True when this row came from window discovery rather than a native session store.
    /// The UI badges these so the user never mistakes best-effort for ground truth.
    var isWindowLevel: Bool = false

    var jumpable: Bool { jumpURL != nil || isWindowLevel }
}

// MARK: - Persistence payload

struct PersistedState: Codable {
    var hiddenTasks: [String] = []
}

// MARK: - Color helper

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

// MARK: - Formatting

enum Fmt {
    static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        f.locale = Locale(identifier: "zh_CN")
        return f
    }()

    static func ago(_ date: Date) -> String {
        let s = Date().timeIntervalSince(date)
        if s < 60 { return "刚刚" }
        if s < 3600 { return "\(Int(s / 60)) 分钟前" }
        if s < 86400 { return "\(Int(s / 3600)) 小时前" }
        if s < 86400 * 7 { return "\(Int(s / 86400)) 天前" }
        return relative.localizedString(for: date, relativeTo: Date())
    }
}
