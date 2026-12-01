# 更新日志（Changelog）

本项目的所有重要变更都会记录在此文件中。

格式遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [语义化版本 2.0.0](https://semver.org/lang/zh-CN/)。

## [1.2.0] - 2026-12-01

### 修复（Fixed）
- **修复 macOS 26 快捷面板布局约束死循环闪退**：将 `NSHostingView` 包裹在普通 `NSView` 容器中，同时关闭 `sizingOptions` 与 `safeAreaRegions`，并把面板高度自适应移出 AppKit Display Cycle 异步节流执行，根治 `_postWindowNeedsUpdateConstraints` / `updateAnimatedWindowSize` 引发的 `SIGABRT`。
- **修复右键「服务」弹窗无法唤起**：增强 `ServiceProvider` 剪贴板文本提取兼容性，呼出时调用 `orderFrontRegardless()`，并更新 `Info.plist` 中的中文服务项。
- **修复非 XML 格式回复被误判为空内容**：在 `QuickPanelLogic.displayOutput` 中增加原始文本回退，避免 Codex 等后端未输出 `<improved_prompt>` 标签时丢失有效结果。
- **修复窄窗口下 Show Sidebar 历史记录左侧裁切与底部重叠**：绑定 `NavigationSplitView` 可见性并采用 `.balanced` 样式，展开/收起侧边栏与输出区时自动联动窗口宽度，并为侧边栏底部版本条补充 `.bar` 背景。
- **修复 Claude Code CLI 无法连接本地网关**：在保留 `--setting-sources ""` 隔离参数的前提下，自动从 `~/.claude/settings.json` 注入 `ANTHROPIC_*` 环境变量（如 magpie 网关）。
- **修复仅安装 Command Line Tools 时本地构建失败**：`build.sh` 在缺少 Xcode `xcbuild` 时自动回退为本机单架构 `swift build -c release`。

### 新增（Added）
- **快捷面板预运行前 3 项 + 原位展开**：打开快捷面板即并发预运行排名前 3 的动作，卡片常驻显眼的「复制」「替换」按钮，支持在当前窗口原位展开完整结果而不跳转子页面。
- **动作频率排序与自定义优先级**：优先按本地使用频率排序（无统计数据时回退至最近使用时间，默认将「AI回复提炼」置顶为首项推荐），并在「设置 → 动作」支持拖拽及置顶/上下移自定义优先级。
- **独立自定义外观设置**：新增「设置 → 外观」页，主界面（默认深黑 `#0A0A0D`）与快捷面板（默认 `72%` 透明度 + 毛玻璃模糊）分开配置颜色、预设、0%–100% 透明度与模糊开关，支持高性能模式与一键恢复默认。
- **鼠标移出快捷面板自动关闭**：支持在设置页调节 `1–15 秒` 倒计时（默认 3 秒）及是否显示标题栏实时倒计时，鼠标移回面板时立即取消计时。
- **本地 API 网关直连与一键导入**：`AnthropicProvider` 支持自定义 `Base URL`，并在 Anthropic API / OpenAI 兼容设置页提供从 `~/.claude/settings.json` 一键导入本地网关与 Token。
- **版本号展示与单元测试**：在快捷面板标题栏、菜单栏、主窗口侧边栏底部及设置页底部统一显示版本号（`v1.2.0`），并新增 `QuickPanelLogicTests` 等单元测试。

### 优化（Changed）
- **全中文界面**：主窗口、快捷面板、设置页、菜单栏与右键服务菜单全部中文化，同时保持持久化键名与发给模型的英文指令不变。
- **更紧凑的初始主界面**：默认以紧凑尺寸（`460 × 520`）启动并收起空白右侧结果区，运行动作或打开历史记录后再自动展开。
- **提速优化**：为 `codex exec` 增加低推理档位 `-c model_reasoning_effort="low"`，并在应用启动时后台预热登录 Shell 的 `PATH`。
