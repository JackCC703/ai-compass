import Foundation

// Self-contained checks for the Codex turn-state logic. Compiled together with
// `JSONLines.swift` and `RolloutState.swift` by Tools/checks.sh — this machine has only
// the Command Line Tools, which ship neither XCTest nor swift-testing, so `swift test`
// cannot run here and a plain executable is what actually gets executed.
//
// Fixtures mimic `~/.codex/sessions/**/*.jsonl` as this machine writes them: newline
// delimited JSON where one line is routinely 6–13 KB (a command's stdout, a
// `token_usage_record`, a pasted file). "The last 200 lines" and "the last 400 KB" are
// therefore very different windows, and that difference is what made a running task
// report itself as 任务完成.

var failures = 0
var checks = 0

func check(_ label: String, _ condition: @autoclosure () -> Bool) {
    checks += 1
    if condition() {
        print("  ok   \(label)")
    } else {
        failures += 1
        print("  FAIL \(label)")
    }
}

let dir = FileManager.default.temporaryDirectory
    .appendingPathComponent("aicompass-checks-\(UUID().uuidString)", isDirectory: true)
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

func write(_ lines: [String]) -> String {
    let url = dir.appendingPathComponent("rollout-\(UUID().uuidString).jsonl")
    try! (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    return url.path
}

let base = Date(timeIntervalSince1970: 1_796_000_000)

func timestamp(_ second: Int) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: base.addingTimeInterval(Double(second)))
}

func started(_ second: Int) -> String {
    #"{"timestamp":"\#(timestamp(second))","type":"event_msg","payload":{"type":"task_started","turn_id":"t"}}"#
}

func complete(_ second: Int, _ message: String) -> String {
    let escaped = message
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
    return #"{"timestamp":"\#(timestamp(second))","type":"event_msg","payload":{"type":"task_complete","turn_id":"t","last_agent_message":"\#(escaped)"}}"#
}

/// A tool event carrying a realistic payload — the reason a fixed byte window stops
/// meaning "N lines".
func command(_ second: Int, index: Int, pad: Int = 9_000) -> String {
    let filler = String(repeating: "x", count: pad)
    return #"{"timestamp":"\#(timestamp(second))","type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["echo \#(index)"],"output":"\#(filler)"}}}"#
}

// MARK: - Turn state

print("turn state")
do {
    var lines = [started(0)]
    // ~2.3 MB of work after the boundary — one real Codex turn on this machine spans
    // 1.3–2.2 MB, far past any fixed-size window.
    for i in 0..<250 { lines.append(command(i + 1, index: i)) }
    let summary = RolloutSummary(path: write(lines), now: base.addingTimeInterval(400))
    check("a turn whose task_started is megabytes back reads as running", summary.turnOpen)
    check("the running turn still reports what it is doing", summary.lastActionDescription != nil)
    check("a running turn is not waiting on the user", !summary.awaitingUser)
}

do {
    let summary = RolloutSummary(path: write([started(0), command(1, index: 0, pad: 100), complete(2, "已完成")]),
                                 now: base.addingTimeInterval(10))
    check("a finished turn is not running", !summary.turnOpen)
    check("its closing message is kept", summary.lastAgentMessage == "已完成")
}

do {
    var lines = [started(0)]
    for i in 0..<200 { lines.append(command(i + 1, index: i)) }
    lines.append(complete(300, "上一轮结束"))
    lines.append(started(400))
    lines.append(command(401, index: 1, pad: 500))
    let summary = RolloutSummary(path: write(lines), now: base.addingTimeInterval(500))
    check("the newest boundary wins, even megabytes into the file", summary.turnOpen)
    check("...and clears the previous turn's verdict", !summary.awaitingUser && summary.lastError == nil)
}

// MARK: - Waiting for the user

print("waiting for the user")
do {
    let summary = RolloutSummary(path: write([
        started(0),
        command(1, index: 0, pad: 100),
        complete(2, "NVIDIA 的申请已填好，**尚未提交**。请回答刚才的问题：是否需要工作授权？收到答复后我会继续投递。"),
    ]), now: base.addingTimeInterval(10))
    check("a turn that stops to ask the user is waiting", summary.awaitingUser)
    check("...and is not a failure", summary.lastError == nil)
    check("...and is not running", !summary.turnOpen)
}

do {
    let summary = RolloutSummary(path: write([
        started(0),
        command(1, index: 0, pad: 100),
        complete(2, "已成功提交两份上海实习申请，招聘系统确认收到。"),
    ]), now: base.addingTimeInterval(10))
    check("a turn that ends with a result is done", !summary.awaitingUser)
    check("...and is not a failure", summary.lastError == nil)
}

do {
    let summary = RolloutSummary(path: write([
        started(0),
        command(1, index: 0, pad: 100),
        complete(2, "执行失败：无法连接到服务，请稍后重试。"),
    ]), now: base.addingTimeInterval(10))
    check("a real failure still reads as a failure", summary.lastError != nil)
    check("...and is not mistaken for a question", !summary.awaitingUser)
}

do {
    let summary = RolloutSummary(path: write([
        started(0),
        complete(2, "已经把三条招聘链接填入表格。要继续投递下一批吗？"),
    ]), now: base.addingTimeInterval(10))
    check("a closing question mark counts even without keywords", summary.awaitingUser)
}

do {
    let summary = RolloutSummary(path: write([
        started(0),
        complete(2, "做完了。\n\n- **突出产品特性** — 展示运行中、等待确认、任务完成的实时变化。\n- 演示任务尚未接入真实数据。\n\n建议打开声音观看。"),
    ]), now: base.addingTimeInterval(10))
    check("a summary that merely mentions 等待确认 is not waiting", !summary.awaitingUser)
}

// MARK: - Stalled sessions

print("stalled sessions")
do {
    let path = write([started(0), command(1, index: 0, pad: 100)])
    let fresh = RolloutSummary(path: path, stallAfter: RolloutSummary.stallAfter,
                               now: base.addingTimeInterval(120))
    check("an open turn with recent output stays running", fresh.turnOpen)

    let stale = RolloutSummary(path: path, stallAfter: RolloutSummary.stallAfter,
                               now: base.addingTimeInterval(7 * 3600))
    check("an open turn silent for 7h is reported as stopped", !stale.turnOpen && stale.stopped)
    check("a stopped turn is not a failure", stale.lastError == nil)
}

do {
    // The policy, not just the mechanism: a stopped Codex session leaves its turn open
    // forever, so the cutoff has to be minutes. 5 minutes is the longest silence seen
    // inside a live turn on this machine — the cutoff must clear it with headroom.
    let path = write([started(0), command(1, index: 0, pad: 100)])
    let quiet = RolloutSummary(path: path, stallAfter: RolloutSummary.stallAfter,
                               now: base.addingTimeInterval(1 + 5 * 60))
    check("a 5-minute silence inside a live turn is still running", quiet.turnOpen)

    let barelyQuiet = RolloutSummary(path: path, stallAfter: RolloutSummary.stallAfter,
                                     now: base.addingTimeInterval(1 + 9 * 60))
    check("a 9-minute silence is still running", barelyQuiet.turnOpen)

    let stopped = RolloutSummary(path: path, stallAfter: RolloutSummary.stallAfter,
                                 now: base.addingTimeInterval(1 + 11 * 60))
    check("11 silent minutes is reported as stopped, not failed",
          !stopped.turnOpen && stopped.stopped && stopped.lastError == nil)
    check("...and keeps where the turn stopped for the row", stopped.lastActionDescription != nil)
}

// MARK: - Tail reader

print("tail reader")
do {
    let lines = (0..<400).map { index in
        #"{"n":\#(index),"pad":"\#(String(repeating: "x", count: 8_000))"}"#
    }
    let read = JSONLines.read(path: write(lines), tail: 200)
    check("200 lines means 200 lines, not one 400 KB window", read.count == 200)

    let first = (try? JSONSerialization.jsonObject(with: read[0])) as? [String: Any]
    check("the window starts on a line boundary", first?["n"] as? Int == 200)
    let last = (try? JSONSerialization.jsonObject(with: read[199])) as? [String: Any]
    check("the newest line is included", last?["n"] as? Int == 399)
}

do {
    let read = JSONLines.read(path: write([#"{"n":0}"#, #"{"n":1}"#]), tail: 200)
    check("a file shorter than the request returns every line", read.count == 2)
}

do {
    let path = write(["ignored", "first", "", "last"])
    let text = { (lines: [Data]) in lines.map { String(decoding: $0, as: UTF8.self) } }
    check("the byte limit skips a clipped line and retains later whole lines",
          text(JSONLines.readLastLines(path: path, count: 4, maxBytes: 13)) == ["first", "last"])
    let handle = try! FileHandle(forWritingTo: URL(fileURLWithPath: path))
    try! handle.truncate(atOffset: try! handle.seekToEnd() - 1)
    try! handle.close()
    check("an unterminated final line is still returned",
          text(JSONLines.read(path: path, tail: 2)) == ["first", "last"])
}

// MARK: - Cached log state

print("log cache")
do {
    let path = write([started(0)])
    let cache = LogCache<RolloutSummary>()
    var parses = 0
    func read() -> RolloutSummary? {
        defer { cache.finishScan() }
        return cache.read(path: path) {
            parses += 1
            return RolloutSummary.read(path: path)
        }
    }

    check("the first scan reads the open turn", read()?.turnOpen == true && parses == 1)
    var stalled = read()
    stalled?.markStalled(after: RolloutSummary.stallAfter, now: base.addingTimeInterval(1 + 11 * 60))
    check("an unchanged cached turn can still time out",
          stalled?.stopped == true && stalled?.turnOpen == false && parses == 1)
    check("a timeout does not mutate the cached log state", read()?.turnOpen == true && parses == 1)

    let url = URL(fileURLWithPath: path)
    let handle = try! FileHandle(forWritingTo: url)
    _ = try! handle.seekToEnd()
    try! handle.write(contentsOf: Data((complete(1, "已完成") + "\n").utf8))
    try! handle.close()
    check("the next scan detects an appended completion",
          read()?.turnOpen == false && parses == 2)

    try! (started(2) + "\n").write(to: url, atomically: true, encoding: .utf8)
    check("replacing a log invalidates the cached result", read()?.turnOpen == true && parses == 3)
    try! FileManager.default.removeItem(at: url)
    check("deleting a log drops its cached result", read() == nil && parses == 4)
}

// MARK: - Summary

try? FileManager.default.removeItem(at: dir)
print("")
if failures == 0 {
    print("\(checks) checks passed")
    exit(0)
} else {
    print("\(failures) of \(checks) checks FAILED")
    exit(1)
}
