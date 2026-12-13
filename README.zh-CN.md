<p align="center">
	<img width="100" height="100" src="assets/icon.png" alt="AI Compass logo">
</p>

<h1 align="center">AI Compass</h1>

<p align="center">
	把 Claude Code、Codex、ChatGPT、Gemini 的会话收进刘海里的一块常驻面板。
</p>

<p align="center">
	<a href="#运行">运行</a>
	 |
	<a href="#接入能力">接入能力</a>
	 |
	<a href="#交互">交互</a>
	 |
	<a href="#架构">架构</a>
	 |
	<a href="README.md">English</a>
</p>

<p align="center">
	<a href="https://github.com/JackCC703/ai-compass"><img src="https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple&logoColor=white" alt="Platform"></a>
	<a href="https://github.com/JackCC703/ai-compass"><img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift"></a>
	<a href="Package.swift"><img src="https://img.shields.io/badge/dependencies-none-brightgreen" alt="No dependencies"></a>
	<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License"></a>
</p>

<p align="center">
	<a href="https://github.com/JackCC703/ai-compass/releases/download/v0.1.0/ai-compass-v2.mp4">
		<img src="assets/demo.gif" alt="在 Mac 刘海面板查看 Codex 测试完成状态，点击跳回等待确认的 Claude Code 会话。">
	</a>
</p>

<p align="center">
	<a href="https://github.com/JackCC703/ai-compass/releases/download/v0.1.0/ai-compass-v2.mp4">▶ 观看 25 秒有声演示</a>
</p>

同时开着 Claude Code、Codex、ChatGPT 和 Gemini 的时候，最难回答的问题不是「哪个还在跑」，而是「它到底跑完了没有」。AI Compass 把本机所有 AI 会话收进屏幕顶部一块跟着刘海走的面板：谁在跑、谁在等你确认、谁刚刚失败、谁十分钟前就完成了，一眼扫过去就有答案，点一下直接回到原会话。

它不做代理、不做转发、不碰任何模型 API。读的全是本机已有的会话文件、SQLite 和窗口标题，算完之后只留在这台机器上。

## 为什么是 AI Compass

- **常驻，但不打扰。** 折叠态是刘海向两侧各延伸 32pt 的一条纯黑，不压浏览器标签栏，不抢焦点，全屏下也在。
- **真实状态，不是窗口猜测。** Claude Code 和 Codex 走深度接入，读会话文件与 rollout 尾部，能分清运行中、等你确认、报错和跑完。
- **点一下就回去。** Claude 投递 `claude://code/continue?session=…` 并主动激活应用，Codex 走 `codex://threads/…`，不用自己回去翻窗口。
- **原生无依赖。** AppKit + SwiftUI，SPM 构建，ad-hoc 签名即可运行，没有 Electron，没有 WebView，没有第三方包。
- **数据不出本机。** 全部信息在本地解析；隐藏的任务只会写进 Application Support 里的一个小状态文件。
- **界面上不撒谎。** 只能拿到窗口标题的那两个应用，任务行会带一个角标，明确表示精度只到窗口级。

## 接入能力

| 应用 | 数据来源 | 状态粒度 | 跳转 | 结论 |
|---|---|---|---|---|
| Claude Code（桌面端） | `~/.claude/sessions/<pid>.json` + `~/.claude/projects/**/*.jsonl` 增量读尾部 | 会话级：运行中 / 等待确认 / 已完成 / 异常 | `claude://code/continue?session=local_<id>`，实测打开对应会话 | 深度接入 |
| Codex | `~/.codex/state_5.sqlite` 的 `threads` 表 + `rollout_path` JSONL 尾部 | 轮次级：以最新 `task_started` / `task_complete` 为界；收尾消息在提问 → 等待确认，报错 → 异常 | `codex://threads/<id>` 唤起 Codex 面板，是否精确选中该 thread 随版本而异 | 深度接入（跳转降级） |
| ChatGPT 桌面端 | 无本地会话库；`CGWindowListCopyWindowInfo` 读窗口标题 | 窗口级：前台 / 非前台 | 激活应用 | 降级接入 |
| Gemini 桌面端 | 同上 | 窗口级 | 激活应用 | 降级接入 |

调研期间撞到的几个硬事实，记下来省得下次重新踩：

- **ChatGPT 桌面端与 Codex 共用 bundle id `com.openai.codex`**，`codex:` scheme 也注册在 ChatGPT.app 里。按 `com.openai.chat` 去找会一无所获。
- **`claude://` 同时被 Claude 聊天端和 Claude Code 的 Electron 副本注册**，只有 Code 端处理 `claude://code/...`。
- **Electron 应用收到 deep link 后不会自己激活窗口**（Claude、ChatGPT 都一样），所以跳转必须「投递 URL + 主动 activate bundle」，否则点任务看起来毫无反应。
- Gemini 桌面端没有可读的会话存储，窗口标题是唯一线索。

## 交互

| 状态 | 行为 |
| --- | --- |
| 折叠 | 刘海 + 两侧各 32pt 肩部，肩部上是按优先级着色的状态点和数字（异常 / 待确认 / 运行中 取一个） |
| 悬停 | 停留 0.12s 展开，只够挡掉「扫过顶部」的误触；窗口 frame 用 0.22s 缓动做唯一的运动 |
| 展开 | 从屏幕物理顶边向下生长，看起来是刘海「变宽」；头部拆进左右两肩，中间 179pt 留给摄像头 |
| 点击任务 | 投递深链并激活对应应用；右键可隐藏，设置里一键恢复 |
| 状态变化 | running → completed / needsInput / failed 时发通知，60 秒内同一任务不重复 |

没有刘海的显示器会自动回退为贴 `visibleFrame` 上沿的悬浮面板。

## 运行

需要 macOS 14+ 和 Xcode Command Line Tools。

```bash
git clone https://github.com/JackCC703/ai-compass.git
cd ai-compass
./build.sh --run
```

| 命令 | 作用 |
| --- | --- |
| `./build.sh` | 构建，产出 `build/AI Compass.app` |
| `./build.sh --release` | Release 构建 |
| `./build.sh --run` | 构建并启动（会先杀掉旧进程） |
| `./Tools/checks.sh` | Codex 状态判定自检 |

调试入口：

| 参数 | 作用 |
| --- | --- |
| `--probe` | 打印各源扫到的任务，不开窗 |
| `--expanded` | 直接以展开态启动 |
| `--jump <id片段>` | 走一遍真实跳转流程 |

首次启动会请求通知权限。ChatGPT / Gemini 的窗口标题需要「屏幕录制」权限；没授予也不报错，只是少列这几个任务。

## 架构

| 路径 | 内容 |
| --- | --- |
| `Sources/AICompass/App.swift` | `NSApplicationDelegate`：面板、状态栏菜单、`--jump` 调试入口 |
| `Sources/AICompass/Probe.swift` | `--probe` 无头诊断 |
| `Core/Models.swift` | `AIProvider` / `TaskStatus` / `AITask` / `Project` |
| `Core/TaskStore.swift` | 扫描循环、状态迁移 → 通知 |
| `Core/StateStore.swift` | 隐藏的任务，持久化到 Application Support |
| `Core/IslandCoordinator.swift` | 展开状态 + 由行数推导面板高度 |
| `Core/SQLiteReader.swift` | 只读 SQLite 封装 + JSONL 尾部读取 |
| `Providers/` | `ClaudeProvider` / `CodexProvider` / `WindowProvider` |
| `UI/` | 面板、折叠态、展开视图、任务行、设置、设计 token |

状态来源有优先级：实时 session 文件（带 pid 存活校验）> 转录尾部 > rollout 尾部 > 窗口前台状态。

## 设计取舍

- **面板是 `NSPanel`，不是 `NSWindow`。** `.nonactivatingPanel` + `level = .statusBar` + `canJoinAllSpaces/fullScreenAuxiliary`，点开面板不抢当前 App 的焦点。
- **窗口高度由行数推导，不靠 SwiftUI 自测。** 让 SwiftUI 上报理想尺寸会和 AppKit 抢约束，直接把进程打崩（`needs another Update Constraints in Window pass`）。
- **`NSHostingView` 不当 `contentView`。** 中间垫一个普通 `NSView` 并设 `sizingOptions = []`，这是上面那个崩溃的根因修复。
- **位置读刘海几何。** 用 `NSScreen.safeAreaInsets.top` 判有没有刘海，用 `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` 量刘海宽度（本机实测 32pt / 179pt）；填充用不透光纯黑并关掉窗口阴影——半透明材质贴在物理不发光区旁边都会显灰。
- **扫描在串行队列上跑，主线程只收结果。** `previousStatus` 做差集，只在真正迁移时发通知。
- **悬停只让一个东西动。** 早先同时叠了 spring 缩放、窗口动画和一次延迟的高度校正，看起来就是「卡两下」。

## 已知限制

- ChatGPT / Gemini 只能拿到窗口标题，状态是「在前台=运行中」，不是真实执行状态。
- Codex 的 thread 级深链会唤起 Codex 面板，但不保证选中具体对话。
- 窗口标题需要屏幕录制权限；无权限时不报错，只是少列任务。
- 只测过本机 macOS 版本，旧系统上的刘海几何与 API 行为未验证。

## 参与

Issue、PR、设计意见都欢迎。改动请保持两条底线：不引入第三方依赖，不把本机数据发到任何外部服务。

## License

[MIT](LICENSE)
