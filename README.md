# AI Compass

macOS 顶部悬浮的「灵动岛」式 AI 工作管理面板：统一收拢 Claude Code、Codex、ChatGPT、Gemini 里的会话与任务，实时显示状态、点击直接跳回原会话。

- 原生 AppKit + SwiftUI（无 Electron、无 WebView）
- 无第三方依赖，SPM 构建，ad-hoc 签名即可运行
- 全部数据来自本机，不经过任何模型 API

## 运行

```bash
./build.sh --run          # 构建 build/AI Compass.app 并启动
./build.sh               # 只构建
./Tools/checks.sh        # Codex 状态判定自检（本机只有 CLT，跑不了 swift test）
```

首次启动会请求通知权限；窗口标题类数据（见下文「降级接入」）需要系统设置里给 AI Compass 开「屏幕录制」，否则只能拿到应用名而拿不到标题。

调试用参数：

```bash
./build/AI\ Compass.app/Contents/MacOS/AICompass --probe        # 打印各源扫到的任务，不开窗
./build/AI\ Compass.app/Contents/MacOS/AICompass --expanded     # 直接以展开态启动
./build/AI\ Compass.app/Contents/MacOS/AICompass --jump <id片段> # 走一遍真实跳转流程
```

## 各平台接入可行性（实测结论）

| 应用 | 数据来源 | 状态粒度 | 跳转 | 结论 |
|---|---|---|---|---|
| Claude Code（桌面端） | `~/.claude/sessions/<pid>.json` + `~/.claude/projects/**/*.jsonl` 增量读尾部 | 会话级：运行中 / 等待确认 / 已完成 / 异常 | `claude://code/continue?session=local_<id>`，已实测打开对应会话 | 深度接入 |
| Codex | `~/.codex/state_5.sqlite` 的 `threads` 表 + `rollout_path` JSONL 尾部 | 轮次级：以最新的 `task_started` / `task_complete` 为界判断是否还在跑；收尾消息在向你提问 → 等待确认，报错 → 异常 | `codex://threads/<id>` 唤起 ChatGPT 的 Codex 面板；**是否精确选中该 thread 随版本而异，未验证到稳定** | 深度接入（跳转部分降级） |
| ChatGPT 桌面端 | 无本地会话库；`CGWindowListCopyWindowInfo` 读窗口标题 | 窗口级：前台 / 非前台 | 激活应用 | 降级接入 |
| Gemini 桌面端 | 同上 | 窗口级 | 激活应用 | 降级接入 |

调研过程中的几个硬事实：

- **ChatGPT 桌面端与 Codex 共用一个 bundle id `com.openai.codex`**，且 `codex:` scheme 注册在 ChatGPT.app 里。按 `com.openai.chat` 去找会一无所获。
- **`claude://` 同时被 Claude 聊天端和 Claude Code 的 Electron 副本注册**，而 `claude://code/...` 只有 Code 端处理。Electron 应用收到 deep link 后**不会自己激活窗口**（Claude、ChatGPT 均如此），所以跳转必须「投递 URL + 主动 activate bundle」，否则点任务看起来毫无反应。这条是实测出来的，不是猜的。
- Gemini 桌面端没有可读的会话存储，窗口标题是唯一线索。

## 架构

```
Sources/AICompass/
├─ App.swift              # NSApplicationDelegate：面板、状态栏菜单、--jump 调试入口
├─ Probe.swift            # --probe 无头诊断
├─ Core/
│  ├─ Models.swift        # AIProvider / TaskStatus / AITask / Project
│  ├─ StateStore.swift    # 隐藏的任务，持久化到 Application Support
│  ├─ TaskStore.swift     # 扫描循环、状态迁移 → 通知
│  ├─ IslandCoordinator.swift # 展开状态 + 由行数推导面板高度
│  └─ SQLiteReader.swift  # 只读 SQLite 封装 + JSONL 尾部读取
├─ Providers/             # ClaudeProvider / CodexProvider / WindowProvider
└─ UI/                    # 面板、展开视图、任务行、设置、设计 token
```

关键决策：

0. **位置：和刘海融为一体，不浮在菜单栏下面**。之前的版本贴着 `visibleFrame` 上沿，会压住浏览器标签栏。现在读 `NSScreen.safeAreaInsets.top` 判定有没有刘海、用 `auxiliaryTopLeftArea`/`auxiliaryTopRightArea` 的间隙量出刘海宽度（本机实测 32pt / 179pt），折叠态是「刘海 + 两侧各 32pt 肩部」的纯黑矩形（本机 243×32）：顶边贴屏幕物理上沿、底边与刘海底边严格对齐、不溢出到内容区，填充是不透光的纯黑（刘海是物理不发光区域，任何半透明材质放在旁边都会显灰），并关掉窗口阴影，避免菜单栏上出现灰色光晕。状态信息压缩进两侧肩部——一个按优先级着色的状态点加数字，中间被刘海物理遮住的部分不放内容。展开态也同样从屏幕物理顶边向下生长——它看起来应该是刘海「变宽」，而不是掉到菜单栏下面的一张卡片。为了让顶部那条和刘海等高的区域不成为一块空黑带，展开时的头部被拆成左右两半放进刘海两侧的肩部：左边是当前最紧急一类任务的计数（异常 / 待确认 / 运行中，按优先级取一个），右边是刷新时间、刷新、收起，中间 179pt 正好让给物理刘海（`Color.clear` 定位，绝不画在摄像头下面）。展开高度因此按「刘海高度 + 行数」推导，收起时再缩回刘海矩形。没有刘海的显示器自动回退为原来的悬浮位置。

1. **面板是 `NSPanel` 而不是 `NSWindow`**：`.nonactivatingPanel` + `level = .statusBar` + `canJoinAllSpaces/fullScreenAuxiliary`，点开面板不会抢走当前 App 的焦点，全屏桌面下也可见。
2. **窗口高度由行数推导，不靠 SwiftUI 自测**。`IslandCoordinator.expandedHeight()` 用 `visibleRowEstimate` 算高度，窗口和视图读同一个值；让 SwiftUI 上报理想尺寸会和 AppKit 抢约束，直接把进程打崩（`needs another Update Constraints in Window pass`）。
3. **`NSHostingView` 绝不直接当 `contentView`**，中间垫一个普通 `NSView`，并设 `sizingOptions = []`。这是上面那个崩溃的根因修复。
4. **扫描在串行队列上跑，主线程只收结果**；`previousStatus` 做差集，只在 running→completed / →needsInput / →failed 时发通知，并做 60 秒去重。
5. **悬停展开只让一个东西动**。鼠标进入后停留 0.12s 就展开（只够挡掉「扫过顶部」的误触），窗口 frame 用 0.22s 自定义缓动曲线做唯一的运动，SwiftUI 只做 0.16s 的淡入——早先同时叠了 spring 缩放、0.3s 窗口动画和一次延迟 120ms 的重复高度校正，看起来就是「卡两下」。行数变化触发的重新贴合也会跳过「高度没变」的情况。

6. **状态来源优先级**：实时 session 文件（有 pid 存活校验）> 转录尾部 > rollout 尾部 > 窗口前台状态。窗口级任务在 UI 上带 `rectangle.on.rectangle` 角标，明确表示「只能到这个精度」。

## 已知限制

- ChatGPT / Gemini 只能拿到窗口标题，状态是「在前台=运行中」，不是真实执行状态。
- Codex 的 thread 级深链在当前版本会唤起 Codex 面板但不保证选中具体对话。
- 窗口标题需要屏幕录制权限；无权限时不报错，只是少列任务。
