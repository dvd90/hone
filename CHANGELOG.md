# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.2.0] - 2026-11-27

### Fixed
- **macOS 26 layout crash in Quick Panel**: Wrapped `NSHostingView` inside a plain `NSView` container with `sizingOptions = []` and `safeAreaRegions = []`, and decoupled adaptive panel resizing from AppKit's display cycle (`_postWindowNeedsUpdateConstraints` / `updateAnimatedWindowSize` `SIGABRT`).
- **Services menu & popup reliability**: Improved pasteboard text extraction in `ServiceProvider`, forced panel presentation with `orderFrontRegardless()`, and refreshed `Info.plist` service entries.
- **Empty output on non-XML replies**: Added raw-text fallback in `QuickPanelLogic.displayOutput` so `Improve Prompt` never discards valid replies that omit `<improved_prompt>` tags.
- **Sidebar clipping on narrow main window**: Bound `NavigationSplitView` visibility with `.balanced` style and synchronized window width expansion/contraction across sidebar, input, and output panes; added opaque `.bar` backing to the sidebar footer.
- **Claude Code CLI with local gateways**: Forwarded `ANTHROPIC_*` environment variables from `~/.claude/settings.json` into `claude` subprocesses while keeping `--setting-sources ""` isolation intact.
- **Local builds without full Xcode**: Updated `build.sh` to fall back to native single-architecture `swift build -c release` when `xcbuild` is unavailable.

### Added
- **Preloaded Top-3 Quick Panel**: Concurrently pre-runs the top 3 actions on open, displays results inline with prominent **Copy** and **Replace** buttons, and supports in-place full-text expansion without navigating to a sub-window.
- **Action priority ranking & customization**: Ranks actions by local usage frequency (with documented fallback to most-recent history timestamp when no frequency stats exist), pins `AI回复提炼` as the primary recommended action by default, and supports drag-and-drop / one-click priority reordering in **Settings → Actions**.
- **Independent appearance customization**: Added **Settings → Appearance** with separate color pickers, presets, 0%–100% opacity sliders, and frosted-glass (`NSVisualEffectView`) blur toggles for the main window (deep near-black default) and quick panel (72% translucent frosted glass default), plus a **High-Performance Mode** toggle and **Reset to Defaults**.
- **Configurable hover-exit auto-close**: Automatically closes the quick panel after a configurable countdown (1–15s, default 3s) when the pointer leaves, cancels immediately on re-enter, and optionally displays a live countdown badge in the panel header.
- **Local API gateway support**: Added customizable `Base URL` to `AnthropicProvider` and one-click import from `~/.claude/settings.json` for both Anthropic API and OpenAI-compatible providers.
- **Version visibility**: Surfaced app version & build number (`v1.2.0 (12)`) in the quick panel header, menu bar, main window sidebar, and Settings footer.
- **Unit tests**: Added `QuickPanelLogicTests` and expanded `AppStateTests` and `PersistenceTests`.

### Changed
- **Full Chinese UI localization**: Localized the main window, quick panel, Settings, menu bar, and macOS Services labels into Chinese while preserving persisted raw values and English LLM system prompts.
- **Compact adaptive main window**: Starts compact (`460 × 520`) with the output pane hidden until an action runs or a history item is opened.
- **Faster Codex CLI & startup**: Enabled `-c model_reasoning_effort="low"` for `codex exec` and pre-warmed login shell `PATH` loading at app launch.
