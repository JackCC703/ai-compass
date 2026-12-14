import Foundation

/// Turn state of one Codex rollout, read from the tail of its JSONL event stream.
///
/// The only reliable statement about "is Codex still working" is the newest turn
/// boundary: `task_started` (open) or `task_complete` (closed). Everything in between is
/// activity detail. Both the boundary and the assistant's closing message can sit
/// megabytes back — one turn on this machine routinely spans 1.3–2.2 MB — so the reader
/// keeps widening its window until it has found a boundary, instead of reading a fixed
/// number of bytes and hoping.
struct RolloutSummary {
    var turnOpen: Bool = false
    var lastTurnStart: Date?
    var lastEventAt: Date = .distantPast
    var lastError: String?
    var lastAgentMessage: String?
    var lastActionDescription: String?
    var messageCount: Int = 0
    /// The turn ended by asking the user something — blocked, not finished.
    var awaitingUser: Bool = false
    /// The turn never closed and went silent long enough to be assumed dead.
    var stopped: Bool = false

    init(path: String, stallAfter: TimeInterval? = nil, now: Date = Date()) {
        self = Self.read(path: path) ?? Self()
        if let stallAfter { markStalled(after: stallAfter, now: now) }
    }

    private init() {}

    static func read(path: String) -> Self? {
        let lines = Self.readUntilBoundary(path: path)
        guard !lines.isEmpty else { return nil }
        return Self(lines: lines)
    }

    private init(lines: [Data]) {
        for data in lines {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let ts = obj["timestamp"] as? String, let d = Self.parse(ts) {
                lastEventAt = max(lastEventAt, d)
            }
            guard let type = obj["type"] as? String, type == "event_msg",
                  let payload = obj["payload"] as? [String: Any],
                  let ptype = payload["type"] as? String else { continue }

            switch ptype {
            case "task_started":
                turnOpen = true
                awaitingUser = false
                lastTurnStart = parseTimestamp(payload, fallback: lastEventAt)
                lastError = nil
                lastActionDescription = "Codex 正在处理"
            case "task_complete":
                turnOpen = false
                awaitingUser = false
                lastError = nil
                lastActionDescription = nil
                if let msg = payload["last_agent_message"] as? String, !msg.isEmpty {
                    lastAgentMessage = msg
                    if Self.asksForInput(msg) {
                        awaitingUser = true
                    } else if Self.looksLikeFailure(msg) {
                        lastError = String(msg.prefix(120))
                    }
                }
            default:
                if turnOpen { updateAction(from: payload, ptype: ptype) }
            }
        }
    }

    /// How long an open turn may go silent before it is assumed dead.
    ///
    /// A killed session never writes `task_complete`, so its turn stays open in the log
    /// forever and the island keeps a green dot over work the user already stopped. The
    /// cutoff has to be short enough to catch that and long enough not to fire on a live
    /// turn: across the last 40 rollouts on this machine the longest gap *inside* an open
    /// turn was 5 minutes, and Codex normally emits events every few seconds.
    static let stallAfter: TimeInterval = 10 * 60

    /// Apply to a copy each scan, since a turn can stall without a new log event.
    ///
    /// The turn is closed, not failed. A session the user killed never writes
    /// `task_complete`, and nothing went wrong — it simply stopped being written to. That
    /// belongs with the finished work, not on the error shelf with real failures.
    mutating func markStalled(after stallAfter: TimeInterval, now: Date) {
        if turnOpen, lastEventAt != .distantPast,
           now.timeIntervalSince(lastEventAt) > stallAfter {
            turnOpen = false
            stopped = true
            lastError = nil
        }
    }

    /// Reads the tail, doubling the line count until the newest turn boundary is inside
    /// the window. Bounded so a pathological file cannot pin the scan loop.
    private static func readUntilBoundary(path: String) -> [Data] {
        var count = 200
        while true {
            let lines = JSONLines.read(path: path, tail: count)
            if lines.count < count { return lines }            // whole file, nothing more to get
            if hasBoundary(lines) || count >= 4_000 { return lines }
            count *= 2
        }
    }

    private static func hasBoundary(_ lines: [Data]) -> Bool {
        for data in lines.reversed() {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (obj["type"] as? String) == "event_msg",
                  let payload = obj["payload"] as? [String: Any],
                  let ptype = payload["type"] as? String else { continue }
            if ptype == "task_started" || ptype == "task_complete" { return true }
        }
        return false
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
            if let args = item["arguments"] as? [String: Any], let t = args["title"] as? String {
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

    // MARK: - Message classification

    /// Did the turn stop to ask the user something?
    ///
    /// Codex writes a `task_complete` at the end of *every* turn, so "the turn closed"
    /// says nothing about the task. What separates the two cases is the closing message:
    /// "已提交，系统确认收到" finished the job, while "尚未提交，请回答刚才的问题" is
    /// waiting on the user and must not be announced as 任务完成.
    static func asksForInput(_ message: String) -> Bool {
        let plain = stripMarkdown(message).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plain.isEmpty else { return false }

        // A closing question is the strongest signal, and survives any wording.
        if let lastLine = plain.split(separator: "\n").last {
            let line = lastLine.trimmingCharacters(in: .whitespaces)
            if line.hasSuffix("?") || line.hasSuffix("？") { return true }
        }

        // Only the closing lines can be a request. A summary that merely *mentions*
        // "等待确认" while describing a feature must not read as a question.
        let tail = plain.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(2)
            .joined(separator: "\n")

        // Phrases that address the user directly. Bare status words such as 待确认 / 尚未 /
        // 还没 / 完成后 are left out: they show up in ordinary completion summaries.
        let needles = [
            "请回答", "请回复", "请告知", "请确认", "请你", "请先在",
            "需要你", "等你", "等待你", "告诉我", "收到答复", "请你确认",
            "please confirm", "please let me know", "let me know", "reply with",
            "waiting for your", "waiting on you", "need your", "do you want",
            "should i ", "tell me", "cannot proceed", "can't proceed",
        ]
        let lower = tail.lowercased()
        return needles.contains { lower.contains($0) }
    }

    private static func stripMarkdown(_ s: String) -> String {
        var out = s
        out = out.replacingOccurrences(of: "**", with: "")
        out = out.replacingOccurrences(of: "__", with: "")
        out = out.replacingOccurrences(of: "`", with: "")
        out = out.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1",
                                       options: .regularExpression)
        return out
    }

    private static func looksLikeFailure(_ msg: String) -> Bool {
        // Only the opening sentence decides: a long summary that mentions an error it
        // recovered from is still a successful turn.
        let head = String(stripMarkdown(msg).prefix(160))
        let needles = ["无法", "失败", "错误", "超时", "没能", "couldn't", "failed", "error",
                       "not able to", "I cannot"]
        return needles.contains { head.localizedCaseInsensitiveContains($0) }
    }

    // MARK: - Timestamps

    private func parseTimestamp(_ payload: [String: Any], fallback: Date) -> Date {
        guard let raw = payload["started_at"] as? String, let d = Self.parse(raw) else { return fallback }
        return d
    }

    private static func parse(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}
