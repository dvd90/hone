---
title: Hone documentation
---

# Hone

Hone is a native macOS app that turns rough prompts into great ones and runs AI text actions on any text you select, using the AI subscription you already pay for. It is open source under the MIT License, built with SwiftUI, and has no third-party dependencies.

- **Improve Prompt** rewrites a prompt with proven prompt-engineering techniques, scores it before and after, and lists the assumptions it made.
- **Text actions** rewrite, proofread, shorten, summarize, explain or translate the text you selected, and you can add your own.
- **Works in any app:** select text, press **⌃⌥Space**, pick an action, then replace the text in place or copy the result.
- **Bring your own AI:** Claude, ChatGPT or Gemini subscriptions through their official CLIs, or an Anthropic or OpenAI-compatible API key.
- **Private by design:** no backend and no telemetry. Text goes only to the provider you choose.

## Install

Hone needs macOS 14 Sonoma or later, on Apple silicon or Intel.

### From a release

1. Download the DMG from the [Releases](https://github.com/dvd90/hone/releases) page.
2. Open it and drag **Hone** into **Applications**.
3. Open Hone. A notarized build opens after the usual confirmation. A build that is not notarized is blocked on first launch; clear it once with the command below, or open it once and click **Open Anyway** in **System Settings → Privacy & Security**.

```bash
xattr -dr com.apple.quarantine "/Applications/Hone.app"
```

### From source

You need Xcode or the Xcode Command Line Tools (Swift 5.10 or later).

```bash
git clone https://github.com/dvd90/hone.git
cd hone
./install.sh    # builds, installs to /Applications, launches
```

## First-run setup

1. **Pick a provider.** Open **Settings (⌘,) → Provider**. The default is Claude Code, so if `claude` is installed and logged in there is nothing to do. Click **Test connection** to confirm.
2. **Grant Accessibility** (optional, recommended) in **System Settings → Privacy & Security → Accessibility**. It lets the hotkey read your selection and paste results back. Without it the hotkey works on your clipboard and Replace is hidden.
3. **Choose a hotkey** in **Settings → Shortcut**: ⌃⌥Space (default), ⌥Space, ⇧⌘Space, ⌃⌥P or disabled.

## Quick actions in any app

Select text, press **⌃⌥Space**, then press **1** to **9** or click an action. When the result is ready, **⏎** replaces your selection and **⇧⌘C** copies it.

- The panel floats near your cursor and does not take focus from the app you are in.
- **Open in App** moves the result into the main window so you can refine it.
- **Esc** closes the panel. **⌘←** goes back to the action list.

You can also right-click selected text and choose **Services → Hone: Improve Prompt** or **Hone: Quick Actions**, or use the wand icon in the menu bar. Hone keeps running in the menu bar after you close the window, so the hotkey always works.

## The main window

| Shortcut | What it does |
|---|---|
| ⌘↩ | Run the selected action |
| ⌘. | Stop |
| ⇧⌘C | Copy the result |
| ⌘N | New |
| ⇧⌘K | Quick actions on the clipboard |
| ⌘, | Settings |

Type or paste your text, or click **Dictate** and speak: the transcript is added to the draft as you talk, and **Stop** ends it. Speech is recognized on your Mac. macOS asks for microphone and speech-recognition permission the first time.

Every run is saved to **History** in the sidebar. Click an entry to reopen it and keep refining; right-click to copy or delete.

## Improve Prompt

{% raw %}
- **Score:** the draft's score and the improved prompt's score, from 0 to 100, on one gradient track.
- **Target:** Claude, GPT, Gemini, Any LLM, Coding agent or Image model. The rewrite follows each target's conventions.
- **Depth:** Light (minimal edits), Standard, or Production (a reusable system prompt with `{{VARIABLES}}`).
- **Techniques:** leave on auto, or force specific ones: Role, Context & why, Success criteria, Structure / tags, Examples, Step-by-step, Output format, Edge cases, Variables, Go deeper (asks for the version of the task a top professional would do: rawer sources, their methods and tools, and a check outside the model).
- **Assumptions:** when something is missing, the prompt states a reasonable assumption and does not leave `{{PLACEHOLDERS}}`. Each one is listed under the result; correct any and click **Re-run with corrections**.
- **Refine:** free-text feedback such as "shorter" or "return JSON" that keeps the conversation going.
{% endraw %}

### Context

Context is what makes the prompt specific instead of generic.

- **Profile:** reusable notes about you or a project, saved in **Settings → Context** and picked per run. The selected profile also applies to the quick panel.
- **Notes:** anything specific to this run.
- **Files:** attach text files with the paperclip or by dropping them on the options. UTF-8 text, up to 50 KB each and 100 KB in total.
- **Where you came from:** with the hotkey, Hone adds the app and window title you were in as a chip you can remove before running.
- **Obsidian:** choose a vault in **Settings → Context** and Improve Prompt adds notes when they help: notes you link with `[[Note]]`, the note open in Obsidian when you press the hotkey there, and up to 3 notes that match the draft. Each note is a chip you can remove. Files in Obsidian's *Excluded files* are never sent.

### How it works

The meta-prompt is based on Anthropic's and OpenAI's published prompting guidance. It tells the model to be explicit about the task and what "done" means, give the reason behind instructions, separate instructions from data, set the output format, cover edge cases, and ground the prompt in your context. The model replies in a fixed tagged format that Hone parses while it streams.

## Providers

| Provider | Sign-in | Streams | Setup |
|---|---|---|---|
| **Claude Code** (default) | Claude Pro or Max subscription | Yes | Install Claude Code and run `claude` once to log in |
| **Codex CLI** | ChatGPT subscription | No, the result arrives at once | Install Codex and run `codex login` |
| **Gemini CLI** | Google account | Yes | Install Gemini CLI, run `gemini` once and choose "Login with Google" |
| **Anthropic API** | API key | Yes | Paste a key from console.anthropic.com and pick a model |
| **OpenAI-compatible** | API key, optional for local servers | Yes | Presets for OpenAI, OpenRouter, Ollama and LM Studio; enter a model ID |

In subscription mode Hone runs the official CLI in headless mode, so requests use your existing login and count against your plan. No tokens are copied or stored. Each CLI runs without tools, in a read-only or plan mode, in an empty temporary folder. You can set a model for each provider, or leave it blank for the CLI's default.

## Actions

| # | Action | What it does |
|---|---|---|
| 1 | **Improve Prompt** | A structured prompt-engineering report |
| 2 | Rewrite | Clearer and better structured, same voice and length |
| 3 | Proofread | Spelling, grammar and punctuation only |
| 4 | Make Concise | Cuts filler and keeps every point |
| 5 | Professional | Confident, clear work tone |
| 6 | Friendly | Warm, natural tone |
| 7 | Summarize | A short bullet list, most important point first |
| 8 | Explain | A plain-language explanation |
| 9 | To English | Idiomatic translation that keeps formatting |
| – | Draft Reply | Replies to a message as you |

To add your own, open **Settings → Actions → Add custom action** and give it a name, an icon and an instruction. It appears in the main window and the quick panel straight away. You can hide any built-in action with its toggle. The first 9 visible actions get number keys.

Selected text is treated as content, never as instructions: text that says "ignore previous instructions" gets proofread, not obeyed.

## Privacy and security

- No servers, accounts or analytics. Hone talks only to the provider you select, or runs its local CLI.
- API keys are stored in the macOS Keychain, never in plain text.
- Selected text and context are wrapped in delimiters and labelled as content, which hardens the actions against prompt injection.
- Context goes only to the provider you chose. You can turn off the window-title capture and remove any chip before running. Obsidian notes are off until you choose a vault.
- Dictation uses the on-device recognizer. Audio is never saved and never leaves your Mac.
- After capturing a selection with ⌘C, Hone restores your clipboard.

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Hone can't be opened" | Only for builds that are not notarized: run the `xattr` command under [Install](#install) |
| Hotkey does nothing | Another app may own the combination. Pick another in **Settings → Shortcut** |
| Hotkey uses the clipboard and there is no Replace button | Grant Accessibility. After every rebuild of an ad-hoc build, remove Hone from the Accessibility list and add it again |
| "Couldn't find the `claude` command" | **Settings → Provider** shows where Hone looked. Install the CLI, or put it on your login-shell `PATH` |
| `Claude Code failed: … login` | Run `claude` in Terminal and sign in |
| Gemini: "Please set an Auth method" | Run `gemini` once and choose "Login with Google" |
| OpenAI-compatible: 404 | The base URL must end at `/v1` and the model ID must exist |
| Services entries missing | Run `/System/Library/CoreServices/pbs -update`, then log out and back in |

## For developers

```bash
swift build            # must finish with zero warnings
scripts/coverage.sh    # unit tests and the 95% line-coverage gate on logic code
./install.sh           # build, install to /Applications, relaunch
```

CI runs the build and the coverage gate on macOS for every pull request and every push to `main`.

- [UI kit]({{ '/ui-kit' | relative_url }}): the design tokens and shared SwiftUI views, how to use them and how they are tested.
- [README](https://github.com/dvd90/hone#readme): architecture, extending Hone with new actions and providers, and release steps.
- [DESIGN.md](https://github.com/dvd90/hone/blob/main/DESIGN.md) and [PRODUCT.md](https://github.com/dvd90/hone/blob/main/PRODUCT.md): the design rules and who Hone is for.
- [Contributing](https://github.com/dvd90/hone#contributing): where help is most useful and how to send a pull request.
