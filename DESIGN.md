---
name: Hone
description: Glass over a dusk gradient, for prompts and selected text on macOS.
colors:
  sky: "linear-gradient(135deg, #1B2A49, #4A2C5E, #C2553A) at 55% over the blurred desktop"
  heat: "linear-gradient(90deg, #5AC8FA, #63D471, #FFD60A, #FF9F0A, #FF6A3D)"
  ink: "#1E1E1E"
  accent: "#FF6A3D"
  highlight: "#F0C84B"
  accent-native: "#D4380D"
  muted: "primary at 85%"
typography:
  display:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "52px"
    fontWeight: 100
    fontFeature: "tnum"
  title:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 300
    fontFeature: "tnum"
  headline:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 700
  button:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 500
  body:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 400
  body-mono:
    fontFamily: "SF Mono, ui-monospace, Menlo, monospace"
    fontSize: "13px"
    fontWeight: 400
  callout:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 400
  label:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "10px"
    fontWeight: 600
rounded:
  block: "16px"
  control: "10px"
spacing:
  hair: "6px"
  tight: "8px"
  snug: "10px"
  base: "12px"
  well: "14px"
  pane: "16px"
  rule: "18px"
  pane-wide: "20px"
components:
  block:
    backgroundColor: "ultra-thin material"
    rounded: "{rounded.block}"
    padding: "{spacing.pane}"
  button:
    backgroundColor: "white at 10%"
    rounded: "{rounded.control}"
    typography: "{typography.button}"
  button-prominent:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.ink}"
  section-header:
    typography: "{typography.label}"
  score-block:
    typography: "{typography.display}"
---

# Design System: Hone

## Overview

**Creative North Star: "Glass at dusk"** (the owner's direction, 2026-11-29: like the macOS Weather app, stylish and a bit transparent; it replaces the earlier looks).

Windows blur whatever is behind them and wash it with a dusk gradient. Content sits in frosted blocks with a faint light edge. Numerals are large and thin, section titles are small capitals with a symbol, and the score runs along a heat-gradient bar with a white dot, like Weather's temperature ranges. The quick panel is a floating glass HUD with no window buttons.

The app is always dark (`NSApp.appearance` is set to dark aqua), so text is light on glass everywhere. macOS turns the blur opaque under Reduce Transparency.

Tokens live in `UI/Kit/Tokens.swift`, components in `UI/Kit/Components.swift`.

## Colors

- **Sky** (`sky`): night blue to plum to ember, at 55% over the behind-window blur. This is the ground of every window (`GlassGround`). The main window's sidebar keeps the native sidebar material.
- **Heat** (`heat`): cool blue through green and yellow to orange, across 0 to 100. The score bar, the score ring and every slider.
- **Orange** (`accent`): the primary button, action icons in the quick panel and the brand diamond.
- **Ink** (`ink`): text on the accent and on a toggle that is on.
- **Yellow** (`highlight`): a 22% wash on blocks that need attention (assumptions, errors).
- **Native accent** (`accent-native`): the AccentColor asset, a darker orange so white text on native selection passes WCAG AA.
- **Muted** (primary at 85%): all secondary text.

### Rules
- **Glass, not paint.** Blocks are material; colour comes from the sky behind them, the heat gradient and the one orange action.
- **Heat means score or value.** The gradient appears only on tracks and the score ring.
- **No red.** Errors are a yellow-washed block with a warning icon.
- **Muted, not secondary.** Never the system `.secondary` or `.tertiary` for text.

## Typography

- **Display** (52pt thin, tabular): the score.
- **Title** (`.title2` light, tabular): the score in the compact meter.
- **Headline** (`.headline`): "Hone" in the brand mark.
- **Button** (`.callout` medium): button labels.
- **Body / Body Mono** (13pt): text; prompts are monospaced.
- **Callout** (12pt): the score delta, hints.
- **Label** (`.caption` semibold, capitals): section headers.

Text-field hints are drawn by `placeholder(_:when:)` in muted, because the macOS placeholder grey fails AA.

## Layout

A three-column native split: the history sidebar (200–240px), the input pane (minimum 340px) and the output pane (minimum 400px) over one glass ground; the window is at least 1000 × 640. Settings is 600 × 520.

The quick panel is a fixed 560px glass HUD: a header (brand mark, provider chip), a "Selected text" block, then either an "Actions" grid of tiles (orange-tinted icon, name, key cap 1 to 9), or the compact score, a result block titled with the action, and a footer with quiet actions left and the primary button right. It has no window buttons; Esc closes it and it drags by its background.

The input pane stacks a header row (action menu, count, Paste), the editor block, the options block and a footer with the provider name on the left and the primary button on the right. The output pane stacks blocks 12px apart: score, result, assumptions, diagnosis, changes, then Refine on the ground.

Blocks pad 16px inside. Label/value pairs are `OptionRow`s: muted label left, control right.

## Shapes

Blocks are continuous rounded rectangles at 16px with a 1px edge of white at 14%; buttons at 10px; chips are capsules. The only shadow is under the slider dot.

## Components

- **`GlassGround`**: the window ground: a behind-window blur (`NSVisualEffectView`, HUD material) under the sky gradient.
- **`block(_:)`**: ultra-thin material at the block radius with the light edge, optionally washed with a tint. Callers add padding. Blocks enter by rising 10px and fading in.
- **`KitButtonStyle`** (`.kit`, `.kitProminent`): a glass chip (white at 10%, 22% on hover), or orange with ink text for the one primary action of its area. Dips to 96% on press. Honors `controlSize`; disabled is 40% opacity. `.kit` is the default button style of the main window, quick panel and Settings.
- **`KitToggleStyle`** (`.kit`): the Techniques chips; glass off, solid white with ink text on, cross-fading.
- **`SliderTrack`**: a dim capsule, the heat gradient up to the value (coloured by position), a white dot, and an optional tick. Shared by `KitSlider` and the score.
- **`KitSlider`**: drag anywhere on the track or use the arrow keys; the dot grows while held; VoiceOver sees a standard slider. Used for "Matching notes" in Settings.
- **`SectionHeader`**: a small capitalised muted label with an optional SF Symbol; it pushes whatever follows it in a row to the trailing edge. An accessibility header.
- **`Hairline`**: a faint rule, above section footnotes and the quick panel's footer.
- **`KeyCap`**: a keyboard key hint.
- **`KitForm` / `KitSection`**: a settings page is a scrolling stack of sections on the glass ground; each section is a block with a header, its rows, and an optional footnote under a hairline. Label a control with `OptionRow`: outside a Form, text fields and pickers show no label of their own.
- **`OptionRow`**: muted label left, value or control right.
- **`ContextChip`**: a small glass capsule with an SF Symbol, a middle-truncated name (max 280px) and a remove button labelled "Remove <name>".
- **`BrandMark`**: the orange diamond beside "Hone".
- **`ScoreMeter`** (signature): a frosted block. A large thin number and the delta "from B, +N" sit beside nested rings sharing a base point: the outer ring is 100, the heat-gradient ring is the score, a dashed ring is the score before. Below, a `SliderTrack` shows the same score with a tick at the before position. While running, the before ring and bar wait dimmed; when the after score lands, ring and dot sweep to it over 0.7s. Compact (quick panel) is one row over the bar, without rings. One accessibility element: "Prompt score", "80 out of 100, up from 12" or "Pending".
- **Native, on purpose**: navigation split view and sidebar list, menu, segmented and radio pickers, checkboxes, `.roundedBorder` text fields, the TextEditor, the Settings tab bar, the icon picker in the action editor.

## Motion

- Layout changes: 0.22s smooth through `motion(_:)`, keyed on section presence so streamed text never animates chunk by chunk.
- Buttons, toggles and the slider dot: 0.18s snappy on hover, press, on/off and grab.
- Score: a 0.7s sweep of ring and dot, numeric-text transition on the number.
- The quick panel uses the system utility-window animation.
- All in-app animation is removed under Reduce Motion.

## Do's and Don'ts

- **Do** put every group of content in a block and leave only chrome, the Refine row and footers on the ground.
- **Do** give each area exactly one `.kitProminent` action.
- **Do** use `Color.primary` and `Theme.muted` for text.
- **Do** route animation through `motion(_:)` or check Reduce Motion directly.
- **Don't** paint blocks with solid colour or put an opaque background behind a pane.
- **Don't** use the heat gradient outside tracks and the score ring.
- **Don't** set text in orange or red.
- **Don't** nest a block inside a block.
