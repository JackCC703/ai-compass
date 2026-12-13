<p align="center">
	<img width="100" height="100" src="assets/icon.png" alt="AI Compass logo">
</p>

<h1 align="center">AI Compass</h1>

<p align="center">
	Every AI agent you left running, in one panel under the notch.
</p>

<p align="center">
	<a href="#run">Run</a>
	 |
	<a href="#integrations">Integrations</a>
	 |
	<a href="#interaction">Interaction</a>
	 |
	<a href="#architecture">Architecture</a>
	 |
	<a href="README.zh-CN.md">中文</a>
</p>

<p align="center">
	<a href="https://github.com/JackCC703/ai-compass"><img src="https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple&logoColor=white" alt="Platform"></a>
	<a href="https://github.com/JackCC703/ai-compass"><img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift"></a>
	<a href="Package.swift"><img src="https://img.shields.io/badge/dependencies-none-brightgreen" alt="No dependencies"></a>
	<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License"></a>
</p>

<p align="center">
	<a href="https://github.com/JackCC703/ai-compass/releases/download/v0.1.0/ai-compass-v2.mp4">
		<img src="assets/demo.gif" alt="AI Compass shows Codex finishing its tests and takes you to the Claude Code session waiting for approval.">
	</a>
</p>

<p align="center">
	<a href="https://github.com/JackCC703/ai-compass/releases/download/v0.1.0/ai-compass-v2.mp4">▶ Watch the 25-second demo with sound</a>
</p>

With Claude Code, Codex, ChatGPT and Gemini open at once, the hard question isn't *which one is still running* — it's *did it finish*. AI Compass collects every local AI session into a panel that lives in the notch: what's running, what's waiting on you, what just failed, what finished ten minutes ago. One glance, then one click back to the session.

No proxy, no relay, no model API. It reads the session files, SQLite databases and window titles already on your Mac, and the result never leaves the machine.

## Why AI Compass

- **Always there, never in the way.** Collapsed, it is the notch plus 32 pt of black on either side — it doesn't cover browser tabs, doesn't steal focus, and stays visible in full-screen spaces.
- **Real state, not window guessing.** Claude Code and Codex are deeply integrated: session files and rollout tails tell running, waiting-for-input, failed and done apart.
- **One click back.** Claude gets `claude://code/continue?session=…` and an explicit app activation; Codex gets `codex://threads/…`. You don't go hunting for the window yourself.
- **Native and dependency-free.** AppKit + SwiftUI, built with SPM, runs with an ad-hoc signature. No Electron, no WebView, no third-party packages.
- **Local by design.** Everything is parsed on-device; hidden tasks are the only thing written to disk, in a small file under Application Support.
- **Honest about precision.** The two apps that only expose a window title carry a badge on their rows saying so.

## Integrations

| App | Source | Granularity | Jump | Status |
|---|---|---|---|---|
| Claude Code (desktop) | `~/.claude/sessions/<pid>.json` + incremental tail of `~/.claude/projects/**/*.jsonl` | Session: running / needs input / done / failed | `claude://code/continue?session=local_<id>`, verified to open the session | Deep |
| Codex | `~/.codex/state_5.sqlite` `threads` table + tail of the `rollout_path` JSONL | Turn: bracketed by the latest `task_started` / `task_complete`; a trailing question means needs input, an error means failed | `codex://threads/<id>` raises the Codex panel; whether it selects that exact thread varies by version | Deep (jump degraded) |
| ChatGPT desktop | No local session store; `CGWindowListCopyWindowInfo` reads the window title | Window: frontmost / background | Activate the app | Degraded |
| Gemini desktop | Same | Window | Activate the app | Degraded |

Facts worth writing down from the research, so nobody has to rediscover them:

- **ChatGPT desktop and Codex share the bundle id `com.openai.codex`**, and the `codex:` scheme is registered inside ChatGPT.app. Looking for `com.openai.chat` finds nothing.
- **`claude://` is claimed by both the Claude chat app and Claude Code's Electron copy**; only the Code app handles `claude://code/...`.
- **Electron apps do not raise their own window when they receive a deep link** (Claude and ChatGPT alike), so a jump has to deliver the URL *and* activate the bundle — otherwise clicking a task looks like it did nothing.
- Gemini desktop has no readable session store; the window title is the only signal.

## Interaction

| State | Behaviour |
| --- | --- |
| Collapsed | Notch plus a 32 pt shoulder on each side; the shoulders carry a priority-coloured status dot and count (failed / needs input / running — one of the three) |
| Hover | Expands after 0.12 s, enough to reject a cursor just skimming the top; the window frame moves once, on a 0.22 s ease |
| Expanded | Grows down from the physical top edge, so it reads as the notch getting wider; the header splits into the two shoulders and leaves the middle 179 pt to the camera |
| Click a task | Delivers the deep link and activates the app; right-click hides, Settings restores in one click |
| Status change | Notifies on running → done / needs input / failed, deduplicated per task for 60 s |

On a display without a notch it falls back to a floating panel pinned to the top of `visibleFrame`.

## Run

Requires macOS 14+ and the Xcode Command Line Tools.

```bash
git clone https://github.com/JackCC703/ai-compass.git
cd ai-compass
./build.sh --run
```

| Command | Purpose |
| --- | --- |
| `./build.sh` | Build to `build/AI Compass.app` |
| `./build.sh --release` | Release build |
| `./build.sh --run` | Build, kill the old process and launch |
| `./Tools/checks.sh` | Self-check for Codex status detection |

Debug entry points:

| Flag | Purpose |
| --- | --- |
| `--probe` | Print what each source found, without a window |
| `--expanded` | Start expanded |
| `--jump <id fragment>` | Drive the real jump path once |

The first launch asks for notification permission. ChatGPT / Gemini window titles need Screen Recording; without it nothing breaks, those rows are simply absent.

## Architecture

| Path | What lives there |
| --- | --- |
| `Sources/AICompass/App.swift` | `NSApplicationDelegate`: panel, menu bar item, the `--jump` debug entry |
| `Sources/AICompass/Probe.swift` | Headless `--probe` diagnostics |
| `Core/Models.swift` | `AIProvider` / `TaskStatus` / `AITask` / `Project` |
| `Core/TaskStore.swift` | Scan loop, status transitions → notifications |
| `Core/StateStore.swift` | Hidden tasks, persisted to Application Support |
| `Core/IslandCoordinator.swift` | Expansion state, height derived from the row count |
| `Core/SQLiteReader.swift` | Read-only SQLite wrapper and JSONL tail reading |
| `Providers/` | `ClaudeProvider` / `CodexProvider` / `WindowProvider` |
| `UI/` | Panel, collapsed island, expanded view, task rows, settings, design tokens |

Source priority: live session file (with a pid liveness check) > transcript tail > rollout tail > window foreground state.

## Design notes

- **The panel is an `NSPanel`, not an `NSWindow`.** `.nonactivatingPanel` + `level = .statusBar` + `canJoinAllSpaces/fullScreenAuxiliary`, so opening it doesn't take focus from the front app.
- **Height is derived from the row count, never measured by SwiftUI.** Letting SwiftUI report its ideal size fights AppKit's constraints and takes the process down with `needs another Update Constraints in Window pass`.
- **`NSHostingView` is never the `contentView`.** A plain `NSView` sits in between, with `sizingOptions = []`; that is the fix for the crash above.
- **Position comes from the notch geometry.** `NSScreen.safeAreaInsets.top` says whether there is a notch, `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` measure it (32 pt / 179 pt on this machine). The fill is opaque black with window shadows off — any translucent material next to a physically unlit region reads as grey.
- **Scanning runs on a serial queue; only results come back to the main thread.** `previousStatus` diffs, and notifications fire only on a real transition.
- **Hover moves exactly one thing.** An earlier build stacked a spring scale, a window animation and a delayed height correction, and read as two stutters.

## Known limitations

- ChatGPT / Gemini only expose a window title; "frontmost" is treated as running, which is not real execution state.
- Codex thread deep links raise the panel but do not reliably select the conversation.
- Window titles require Screen Recording; without it nothing breaks, those rows are simply absent.
- Only tested on this machine's macOS version; notch geometry and API behaviour on older systems is unverified.

## Contributing

Issues, pull requests and design notes are welcome. Two rules hold: no third-party dependencies, and no sending local data anywhere.

## License

[MIT](LICENSE)
