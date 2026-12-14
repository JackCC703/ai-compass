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
    private let rollouts = LogCache<RolloutSummary>()
    private var home: String { NSHomeDirectory() }

    func scan() -> [AITask] {
        defer { rollouts.finishScan() }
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

        let now = Date()
        var tasks: [AITask] = []
        for r in rows {
            // A finished thread older than a day is not worth showing in the island,
            // but its project still matters — keep a small window.
            let age = now.timeIntervalSince(r.updated)
            let analyseRollout = age < 86_400 * 2

            var status: TaskStatus = .completed
            var detail: String?
            var startedAt = r.updated
            var lastActivity = r.updated

            if analyseRollout, !r.rollout.isEmpty,
               var roll = rollouts.read(path: r.rollout, load: { RolloutSummary.read(path: r.rollout) }) {
                roll.markStalled(after: RolloutSummary.stallAfter, now: now)
                if roll.lastEventAt > lastActivity { lastActivity = roll.lastEventAt }
                startedAt = roll.lastTurnStart ?? r.updated

                // Precedence: still working > hard failure > blocked on the user > done.
                // A finished turn is not the same thing as a finished *task*: Codex ends
                // every turn, including the ones that stop and ask the user something.
                if roll.turnOpen {
                    status = .running
                    detail = roll.lastActionDescription ?? "Codex 正在执行"
                } else if roll.stopped {
                    // Killed mid-turn: no `task_complete`, but nothing is running either.
                    // It settles next to the finished work, labelled with where it stopped.
                    status = .completed
                    detail = roll.lastActionDescription.map { "已停止，最后在做 \($0)" }
                        ?? "已停止（长时间无输出）"
                } else if let err = roll.lastError {
                    status = .failed
                    detail = err
                } else if roll.awaitingUser {
                    status = .needsInput
                    detail = roll.lastAgentMessage.map { String($0.prefix(120)) } ?? "等待你的回复"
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
                isAlive: status == .running || status == .needsInput,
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
