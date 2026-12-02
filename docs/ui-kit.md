---
title: Hone UI kit
description: "Hone's UI kit: glass over a dusk gradient, for a native macOS SwiftUI app."
permalink: /ui-kit
---

# Hone UI kit

Hone is a native macOS SwiftUI app that improves prompts and runs AI text actions on selected text. Its interface is built from a small kit of design tokens and shared views. This page describes what the kit contains, how to use it and how it is tested.

The kit is not a separate Swift package. It is two files in the app target, [`Sources/PromptForge/UI/Kit/`](https://github.com/dvd90/hone/tree/main/Sources/PromptForge/UI/Kit), with no third-party dependencies. It needs macOS 14 or later and builds in Swift 5 language mode.

## Why it was extracted

Before this work, colors, fills and the score meter lived in one file, `UI/Theme.swift`, and each screen styled its own controls. The extraction split that file in two and moved the shared views out of the screens:

| File | Contents |
|---|---|
| `UI/Kit/Tokens.swift` | The `Theme` enum: colors, gradients, spacing, radii, type styles, the motion curve |
| `UI/Kit/Components.swift` | The shared views and modifiers listed below |
| `Layout.swift` | Pure math for `KitSlider` and `FlowLayout`, kept apart so it is unit tested |

The main window, the quick panel and Settings were then rebuilt on the kit. The work landed on `main` in pull request [#15](https://github.com/dvd90/hone/pull/15), which carried four earlier steps: tokens (#11), base components (#12), the preview catalog (#13) and the app icon set (#14).

## The look

Glass over a dusk gradient. Windows blur whatever is behind them, content sits in frosted blocks with a faint light edge, numerals are large and thin, and the prompt score runs along a cool-to-hot gradient bar with a white dot. The app is always dark. The values and rules are in [`DESIGN.md`](https://github.com/dvd90/hone/blob/main/DESIGN.md).

## Tokens

All tokens are static members of `Theme`.

| Group | Members |
|---|---|
| Colors | `accent` (orange, `#FF6A3D`), `ink` (text on the accent), `highlight` (yellow wash for attention), `muted` (secondary text) |
| Gradients | `sky` (the window ground), `heat` (the score bar and ring) |
| `Theme.Space` | `hair` 6, `tight` 8, `snug` 10, `base` 12, `well` 14, `pane` 16, `rule` 18, `paneWide` 20 |
| `Theme.Radius` | `block` 16, `control` 10 |
| `Theme.Typo` | `display`, `title`, `headline`, `button`, `body`, `bodyMono`, `callout`, `label` |
| Motion | `Theme.motion`, a 0.22 s smooth curve |

Use `Theme.muted` for secondary text instead of the system `.secondary` style; the source notes that a fixed opacity keeps it above WCAG AA on glass.

## Components

| Name | What it is |
|---|---|
| `GlassGround` | The window background: a behind-window blur under the `sky` gradient |
| `.block(_:)` | Modifier that puts a view in a frosted card; pass a color to tint it |
| `.kit`, `.kitProminent` | Button styles: a glass chip, and the orange primary action |
| `.kit` (toggle style) | A toggle drawn as a button: glass when off, solid when on |
| `KitSlider` | A slider on the gradient track; drag it or use the arrow keys |
| `SliderTrack` | The track on its own, used by the slider and the score |
| `SectionHeader` | A small capitalised section title with an optional symbol |
| `KitForm`, `KitSection`, `OptionRow` | A settings page, a titled group in a block, and a label-and-control row |
| `Hairline` | A faint full-width rule |
| `KeyCap` | A keyboard key hint |
| `ContextChip` | A removable chip for a file, note or source app |
| `BrandMark` | The orange diamond beside the name |
| `ScoreMeter` | The prompt score: a large number, nested rings and the gradient bar |
| `.placeholder(_:when:)` | Draws a text-field hint in `Theme.muted` over an empty field |
| `.motion(_:)` | Animates changes keyed on a value, or not at all under Reduce Motion |

## Using it

```swift
import SwiftUI

struct Example: View {
    @State private var strict = false
    @State private var amount = 0.4

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.base) {
            SectionHeader("Options", icon: "slider.horizontal.3")
            Toggle("Strict", isOn: $strict).toggleStyle(.kit)
            KitSlider(value: $amount, range: 0...1)
            Button("Run") {}.buttonStyle(.kitProminent)
        }
        .padding(Theme.Space.pane)
        .block()
        .padding(Theme.Space.pane)
        .buttonStyle(.kit)
        .background(GlassGround())
    }
}
```

Rules the app follows, from `DESIGN.md` and `CLAUDE.md`:

- Put every group of content in a `block`. Never put an opaque background behind a pane.
- One prominent action per area; every other button is `.kit`.
- Settings pages use `KitForm` and `KitSection`, not grouped `Form`s.
- Pickers, checkboxes and text fields stay native.
- Animate with `.motion(_:)` so Reduce Motion is honored.

To use the kit in another project, copy `Tokens.swift`, `Components.swift` and the `KitSlider` extension from `Layout.swift`. The glass ground expects a dark appearance; Hone sets `NSApp.appearance` to dark aqua at launch.

## Previews

`Components.swift` ends with `KitCatalog_Previews`, a catalog that shows every component on the glass ground. It uses `PreviewProvider` and not the `#Preview` macro, so the project still compiles with the Command Line Tools alone.

## How it is tested

- `Tests/PromptForgeTests/TokenTests.swift` asserts the palette, both gradients, the spacing scale, the radii and the type styles, so the code and `DESIGN.md` cannot drift apart unnoticed.
- `ParserTests.testSliderMathMapsPositionsAndClamps` covers the slider's position-to-value math, including clamping and a zero-width track.
- `scripts/coverage.sh` runs every unit test and fails below 95% line coverage on logic code. `Tokens.swift` and `Layout.swift` count toward it. `Components.swift` is view code and is excluded by name, which is why the pure math lives in `Layout.swift`.
- CI runs the build and that coverage gate on macOS for every pull request.

There are no snapshot or UI tests: how the components look is checked by eye in the preview catalog and the running app.

## Build

```bash
swift build            # must finish with zero warnings
scripts/coverage.sh    # unit tests and the 95% gate
./install.sh           # build, install to /Applications, relaunch
```
