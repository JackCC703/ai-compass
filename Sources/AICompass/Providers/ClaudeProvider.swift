import Foundation
import AppKit

/// Claude Code / Claude Desktop.
///
/// Two independent sources are merged:
///  1. `~/.claude/sessions/<pid>.json` — live session state machine written by each
///     running Claude process (`status`: busy/idle/..., `name`, `cwd`, `hostSessionId`).
///  2. `~/.claude/projects/<slug>/<sessionId>.jsonl` — full transcript; we read the
///     tail to recover the title, the model, the last error and the last "question"
///     tool call, which is how "waiting for confirmation" surfaces.
///
/// Deep link: `claude://code/continue?session=local_<hostSessionId>`
/// (verified against the app bundle's URL handler; it focuses a session, never resumes one).
final class ClaudeProvider: TaskProvider {
    let provider: AIProvider = .claudeCode

    private let fm = FileManager.default
    private let transcriptsByRevision = LogCache<TranscriptMeta>()
    private var home: String { NSHomeDirectory() }

    func scan() -> [AITask] {
        defer { transcriptsByRevision.finishScan() }
        var liveBySession: [String: ClaudeSessionRecord] = [:]
        for rec in readLiveSessions() where rec.kind == "interactive" {
            liveBySession[rec.sessionId] = rec
        }

        // Recent transcripts, most recently modified first.
        let transcripts = readTranscriptIndex()
        var tasks: [AITask] = []
        var seen: Set<String> = []

        // 1. Live sessions always surface, even if no transcript was found yet.
        for live in liveBySession.values.sorted(by: { ($0.updatedAt ?? 0) > ($1.updatedAt ?? 0) }) {
            let t = transcript(for: live.sessionId, in: transcripts)
            let task = buildTask(sessionID: live.sessionId, live: live, meta: t)
            seen.insert(live.sessionId)
            tasks.append(task)
        }

        // 2. Recently finished transcripts (no live process) become "completed" entries.
        for entry in transcripts.prefix(40) where !seen.contains(entry.sessionID) {
            guard let meta = readTranscriptMeta(path: entry.path) else { continue }
            // Only surface sessions touched in the last 24h to keep the island useful.
            guard Date().timeIntervalSince(meta.lastActivity) < 86_400 else { continue }
            tasks.append(buildTask(sessionID: entry.sessionID, live: nil, meta: meta, path: entry.path))
        }

        return Array(tasks.prefix(60))
    }

    // MARK: - Live session records

    private struct ClaudeSessionRecord: Decodable {
        let pid: Int
        let sessionId: String
        let cwd: String?
        let hostSessionId: String?
        let name: String?
        let status: String?
        let statusUpdatedAt: Double?
        let updatedAt: Double?
        let kind: String?
        let version: String?
    }

    private func readLiveSessions() -> [ClaudeSessionRecord] {
        let dir = "\(home)/.claude/sessions"
        guard let files = try? fm.contentsOfDirectory(atPath: dir) else { return [] }
        var out: [ClaudeSessionRecord] = []
        for f in files where f.hasSuffix(".json") && !f.hasSuffix(".key") {
            let path = "\(dir)/\(f)"
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let rec = try? JSONDecoder().decode(ClaudeSessionRecord.self, from: data) else { continue }
            // Drop records whose process has exited.
            if kill(pid_t(rec.pid), 0) != 0 { continue }
            out.append(rec)
        }
        return out
    }

    // MARK: - Transcripts

    private struct TranscriptEntry {
        let sessionID: String
        let path: String
        let modified: Date
    }

    private struct TranscriptMeta {
        var title: String?
        var cwd: String?
        var model: String?
        var lastActivity: Date
        var lastRole: String?
        var lastAssistantError: String?
        var lastAgentText: String?
        var pendingQuestion: String?
        var pendingPlanApproval: Bool
        var userTurns: Int
        var tokens: Int?
    }

    private func readTranscriptIndex() -> [TranscriptEntry] {
        let root = "\(home)/.claude/projects"
        guard let dirs = try? fm.contentsOfDirectory(atPath: root) else { return [] }
        var out: [TranscriptEntry] = []
        for d in dirs {
            let dirPath = "\(root)/\(d)"
            guard let files = try? fm.contentsOfDirectory(atPath: dirPath) else { continue }
            for f in files where f.hasSuffix(".jsonl") {
                let p = "\(dirPath)/\(f)"
                let attrs = try? fm.attributesOfItem(atPath: p)
                let mod = (attrs?[.modificationDate] as? Date) ?? .distantPast
                out.append(.init(sessionID: (f as NSString).deletingPathExtension, path: p, modified: mod))
            }
        }
        return out.sorted { $0.modified > $1.modified }
    }

    private func transcript(for sessionID: String, in index: [TranscriptEntry]) -> TranscriptMeta? {
        guard let e = index.first(where: { $0.sessionID == sessionID }) else { return nil }
        return readTranscriptMeta(path: e.path)
    }

    /// Reads the tail of a transcript and extracts the fields we display.
    /// The transcript is append-only JSONL, so only the tail matters for state.
    private func readTranscriptMeta(path: String) -> TranscriptMeta? {
        transcriptsByRevision.read(path: path) { parseTranscript(path: path) }
    }

    private func parseTranscript(path: String) -> TranscriptMeta? {
        let lines = JSONLines.read(path: path, tail: 120)
        guard !lines.isEmpty else { return nil }

        var meta = TranscriptMeta(lastActivity: .distantPast,
                                  pendingPlanApproval: false,
                                  userTurns: 0)
        var lastUserSeenIndex = -1
        var turnUserSeen = false

        for (i, data) in lines.enumerated() {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = obj["type"] as? String else { continue }

            if let ts = obj["timestamp"] as? String, let d = ISO8601DateFormatter.parse(ts) {
                meta.lastActivity = max(meta.lastActivity, d)
            }
            if let cwd = obj["cwd"] as? String, !cwd.isEmpty { meta.cwd = cwd }

            switch type {
            case "custom-title":
                if let t = obj["customTitle"] as? String, !t.isEmpty { meta.title = t }
            case "agent-name":
                if meta.title == nil, let n = obj["agentName"] as? String, !n.isEmpty { meta.title = n }
            case "user":
                meta.lastRole = "user"
                meta.userTurns += 1
                lastUserSeenIndex = i
                turnUserSeen = true
                meta.pendingQuestion = nil
                meta.pendingPlanApproval = false
                // A new turn supersedes whatever the previous one ended with: a failure
                // the user has already acted on is history, not current state.
                meta.lastAssistantError = nil
            case "assistant":
                meta.lastRole = "assistant"
                turnUserSeen = false
                if let msg = obj["message"] as? [String: Any] {
                    if let m = msg["model"] as? String { meta.model = m }
                    if let usage = msg["usage"] as? [String: Any],
                       let out = usage["output_tokens"] as? Int,
                       let inp = usage["input_tokens"] as? Int {
                        meta.tokens = (meta.tokens ?? 0) + out + inp
                    }
                    // Whether this session is in an error state is decided by the LAST
                    // assistant message only. The transcript is append-only: an "API
                    // Error" early in the tail is routinely followed by successful
                    // turns, and earlier code kept showing that stale error forever.
                    var messageError: String?
                    if let content = msg["content"] as? [[String: Any]] {
                        for block in content {
                            guard let btype = block["type"] as? String else { continue }
                            if btype == "tool_use", let name = block["name"] as? String {
                                if name == "AskUserQuestion" {
                                    meta.pendingQuestion = questionSummary(block["input"])
                                } else if name == "ExitPlanMode" {
                                    meta.pendingPlanApproval = true
                                }
                            }
                            if btype == "text", let text = block["text"] as? String {
                                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmed.isEmpty { meta.lastAgentText = trimmed }
                                messageError = text.localizedCaseInsensitiveContains("api error")
                                    ? String(text.prefix(120)) : nil
                            }
                        }
                    }
                    if let stop = msg["stop_reason"] as? String, stop == "error" {
                        messageError = messageError ?? "请求错误"
                    }
                    meta.lastAssistantError = messageError
                }
            default:
                break
            }
        }

        // A pending question/plan prompt only counts if the assistant produced it after
        // the last user turn (i.e. the user has not answered yet).
        if lastUserSeenIndex >= 0, turnUserSeen { /* user spoke last: nothing pending */ }

        if meta.lastActivity == .distantPast {
            meta.lastActivity = (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? Date()
        }
        _ = turnUserSeen
        return meta
    }

    private func questionSummary(_ input: Any?) -> String {
        guard let dict = input as? [String: Any],
              let questions = dict["questions"] as? [[String: Any]],
              let first = questions.first else { return "等待你的选择" }
        if let q = first["question"] as? String { return q }
        return "等待你的选择"
    }

    // MARK: - Task construction

    private func buildTask(sessionID: String, live: ClaudeSessionRecord?, meta: TranscriptMeta?, path: String? = nil) -> AITask {
        let isLive = live != nil
        var status: TaskStatus
        var detail: String?

        if let live {
            switch live.status {
            case "busy", "running", "working":
                status = .running
                detail = "Claude 正在处理"
            case "idle":
                status = .completed
            default:
                status = .completed
            }
        } else {
            status = .completed
        }

        // Transcript-level overrides: a pending question means the agent is blocked on you,
        // and an error surfacing after a finished turn means the run did not succeed.
        if let meta {
            if meta.pendingQuestion != nil || meta.pendingPlanApproval {
                status = .needsInput
                detail = meta.pendingQuestion ?? "等待你确认计划"
            } else if let err = meta.lastAssistantError, status != .running {
                status = .failed
                detail = err
            } else if status == .completed, let msg = meta.lastAgentText {
                detail = String(msg.prefix(110))
            }
        }

        let title = meta?.title
            ?? live?.name
            ?? fallbackTitle(path: path, sessionID: sessionID)

        let started = Date(timeIntervalSince1970: ((live?.updatedAt ?? 0) / 1000))
        let last = meta?.lastActivity ?? Date(timeIntervalSince1970: ((live?.statusUpdatedAt ?? 0) / 1000))

        return AITask(
            id: "\(provider.rawValue):\(sessionID)",
            provider: provider,
            nativeID: sessionID,
            title: title,
            projectPath: meta?.cwd ?? live?.cwd,
            status: status,
            statusDetail: detail,
            lastActivity: last,
            startedAt: started == .distantPast ? last : started,
            jumpURL: deepLink(for: live, sessionID: sessionID),
            isAlive: isLive,
            model: meta?.model,
            tokens: meta?.tokens
        )
    }

    /// Builds the deep link. Only live desktop sessions expose a `local_…` host id, which
    /// is the only session id the app's URL handler accepts; older sessions get a link
    /// that opens the Code tab so the user can pick from the sidebar.
    private func deepLink(for live: ClaudeSessionRecord?, sessionID: String) -> URL? {
        if let host = live?.hostSessionId, host.hasPrefix("local_") {
            return URL(string: "claude://code/continue?session=\(host)&source=desktop_action")
        }
        return URL(string: "claude://code/needs-input?source=desktop_action")
    }
    private func fallbackTitle(path: String?, sessionID: String) -> String {
        String(sessionID.prefix(8))
    }
}

private extension TaskStatus {
    static var idle: TaskStatus { .completed }
}

private extension ISO8601DateFormatter {
    static func parse(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}
