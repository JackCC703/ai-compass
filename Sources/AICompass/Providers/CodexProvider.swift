import Foundation

/// Codex (ChatGPT Desktop's coding agent).
///
/// Source of truth is `~/.codex/state_5.sqlite` — the `threads` table holds one row per
/// conversation with title, cwd, timestamps and the rollout path. We join it with the
/// tail of the rollout JSONL, which carries an event stream:
///   `task_started` / `task_complete` (turn boundaries),
///   `item_completed` with UserMessage / AgentMessage / CommandExecution / McpToolCall.
/// A rollout whose last turn started but never completed = currently running.
///
/// Deep link: `codex://threads/<threadId>` (verified in the app's URL handler).
final class CodexProvider: TaskProvider {
    let provider: AIProvider = .codex
    private var home: String { NSHomeDirectory() }

    func scan() -> [AITask] {
        let db = SQLiteReader(path: "\(home)/.codex/state_5.sqlite")
        guard db.isOpen else { return [] }

        struct Row {
            let id: String
            let title: String
            let cwd: String
            let rollout: String
            let updated: Date
            let archived: Bool
            let model: String?
            let tokens: Int
            let preview: String
        }

        var rows: [Row] = []
        let sql = """
        SELECT id, title, cwd, rollout_path, updated_at, archived, model, tokens_used, preview
        FROM threads
        WHERE archived = 0
        ORDER BY updated_at DESC
        LIMIT 80
        """
        db.query(sql) { st in
            rows.append(Row(
                id: db.string(st, 0) ?? "",
                title: db.string(st, 1) ?? "未命名会话",
                cwd: db.string(st, 2) ?? "",
                rollout: db.string(st, 3) ?? "",
                updated: Date(timeIntervalSince1970: TimeInterval(db.int(st, 4))),
                archived: db.int(st, 5) != 0,
                model: db.string(st, 6),
                tokens: Int(db.int(st, 7)),
                preview: db.string(st, 8) ?? ""
            ))
        }

        var tasks: [AITask] = []
        for r in rows {
            // A finished thread older than a day is not worth showing in the island,
            // but its project still matters — keep a small window.
            let age = Date().timeIntervalSince(r.updated)
            let analyseRollout = age < 86_400 * 2

            var status: TaskStatus = .completed
            var detail: String?
            var startedAt = r.updated
            var lastActivity = r.updated
            var messageCount = 0

            if analyseRollout, !r.rollout.isEmpty {
                let roll = RolloutSummary(path: r.rollout)
                if roll.lastEventAt > lastActivity { lastActivity = roll.lastEventAt }
                startedAt = roll.lastTurnStart ?? r.updated
                messageCount = roll.messageCount

                if roll.turnOpen {
                    status = .running
                    detail = roll.lastActionDescription ?? "Codex 正在执行"
                } else if let err = roll.lastError {
                    status = .failed
                    detail = err
                } else {
                    status = .completed
                    detail = roll.lastAgentMessage.map { String($0.prefix(120)) }
                }
            }

            var title = Self.cleanTitle(r.title)
            if title.isEmpty { title = Self.cleanTitle(r.preview) }
            if title.isEmpty { title = "Codex 会话" }

            tasks.append(AITask(
                id: "\(provider.rawValue):\(r.id)",
                provider: provider,
                nativeID: r.id,
                title: title,
                projectPath: r.cwd.isEmpty ? nil : r.cwd,
                status: status,
                statusDetail: detail,
                lastActivity: lastActivity,
                startedAt: startedAt,
                jumpURL: URL(string: "codex://threads/\(r.id)"),
                isAlive: status == .running,
                model: r.model,
                tokens: r.tokens > 0 ? r.tokens : nil
            ))
        }
        return tasks
    }

    /// Codex stores the *literal first user message* as the title for older threads,
    /// which drags in pasted-file headers, markdown link syntax and plugin mentions.
    /// Strip that scaffolding so the row reads like a task, not like a prompt dump.
    static func cleanTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Drop "[@Plugin](plugin://…)" mentions.
        s = s.replacingOccurrences(of: #"\[@[^\]]*\]\(plugin://[^)]*\)"#,
                                   with: "", options: .regularExpression)
        // Drop "## Heading" lines entirely.
        s = s.replacingOccurrences(of: #"(?m)^#{1,6}.*$"#, with: "", options: .regularExpression)
        // Collapse markdown links to their label.
        s = s.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        // Remove code fences and inline code markers.
        s = s.replacingOccurrences(of: "```", with: " ")
        s = s.replacingOccurrences(of: "`", with: "")

        // Pick the first line that carries real prose.
        let lines = s.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .filter { !$0.hasPrefix("Files mentioned by the user") }
            .filter { !$0.hasPrefix("Files pasted by the user") }
            .filter { !$0.lowercased().hasPrefix("image attachment") }
            .filter { !$0.hasPrefix("<") && !$0.hasSuffix(">") }
        s = lines.first ?? ""

        // A bare URL is a poor title; keep it but shorten.
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        if s.count > 70 { s = String(s.prefix(70)) + "…" }
        return s.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Rollout tail analysis

/// Parses the tail of a Codex rollout file to determine turn state.
private struct RolloutSummary {
    var turnOpen: Bool = false
    var lastTurnStart: Date?
    var lastEventAt: Date = .distantPast
    var lastError: String?
    var lastAgentMessage: String?
    var lastActionDescription: String?
    var messageCount: Int = 0

    init(path: String) {
        let lines = JSONLines.read(path: path, tail: 200)
        guard !lines.isEmpty else { return }

        var sawStartAfterComplete = false

        for data in lines {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let ts = obj["timestamp"] as? String,
               let d = ISO8601DateFormatter().date(from: ts) {
                lastEventAt = max(lastEventAt, d)
            }
            guard let type = obj["type"] as? String,
                  let payload = obj["payload"] as? [String: Any],
                  let ptype = payload["type"] as? String else { continue }

            switch ptype {
            case "task_started":
                turnOpen = true
                sawStartAfterComplete = true
                lastTurnStart = lastEventAt
                lastError = nil
                lastActionDescription = "Codex 正在处理"
            case "task_complete":
                turnOpen = false
                sawStartAfterComplete = false
                if let msg = payload["last_agent_message"] as? String, !msg.isEmpty {
                    lastAgentMessage = msg
                }
                lastActionDescription = nil
                // A completed turn that carries an apologetic/failure message is a soft error.
                if let msg = lastAgentMessage, Self.looksLikeFailure(msg) {
                    lastError = String(msg.prefix(120))
                }
            default:
                if turnOpen { updateAction(from: payload, ptype: ptype) }
            }
        }

        // Defensive: if the file ends right after a start with no further events, the
        // process likely died. Treat as completed rather than a stuck spinner.
        _ = sawStartAfterComplete
        if turnOpen, lastEventAt != .distantPast, Date().timeIntervalSince(lastEventAt) > 3600 {
            turnOpen = false
            lastError = "会话中断（长时间无输出）"
        }
    }

    private mutating func updateAction(from payload: [String: Any], ptype: String) {
        if ptype != "item_completed" { return }
        guard let item = payload["item"] as? [String: Any],
              let itype = item["type"] as? String else { return }
        switch itype {
        case "UserMessage":
            messageCount += 1
        case "CommandExecution":
            if let cmd = item["command"] as? [String], let last = cmd.last {
                lastActionDescription = "执行 \(String(last.prefix(50)))"
            }
        case "FileChange":
            lastActionDescription = "修改文件"
        case "McpToolCall":
            if let title = item["arguments"] as? [String: Any], let t = title["title"] as? String {
                lastActionDescription = t
            } else {
                lastActionDescription = "调用工具"
            }
        case "Extension":
            if let kind = item["kind"] as? String {
                lastActionDescription = kind == "web.search" ? "联网搜索" : kind
            }
        default:
            break
        }
    }

    private static func looksLikeFailure(_ msg: String) -> Bool {
        let needles = ["无法", "失败", "错误", "超时", "没能", "couldn't", "failed", "error",
                       "not able to", "I cannot", "无法确认", "请检查"]
        let head = String(msg.prefix(160))
        return needles.contains { head.localizedCaseInsensitiveContains($0) }
    }
}
