---
name: Hone
description: Paper cards on beige with one orange, for prompts and selected text on macOS.
colors:
  ground: "#DDD3BF"
  ink: "#1E1E1E"
  paper: "#F3EDE1"
  accent: "#FF6A3D"
  highlight: "#F0C84B"
  accent-native: "#D4380D"
  muted: "primary at 85%"
typography:
  display:
    fontFamily: "New York, ui-serif, Georgia, serif"
    fontSize: "44px"
    fontWeight: 400
    fontFeature: "tnum"
  title:
    fontFamily: "New York, ui-serif, Georgia, serif"
    fontSize: "17px"
    fontWeight: 400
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
    fontFamily: "SF Mono, ui-monospace, Menlo, monospace"
    fontSize: "10px"
    fontWeight: 500
rounded:
  block: "8px"
  control: "6px"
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
    backgroundColor: "{colors.paper}"
    rounded: "{rounded.block}"
    padding: "{spacing.pane}"
  button:
    rounded: "{rounded.control}"
    typography: "{typography.button}"
  button-prominent:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.ink}"
  section-header:
    typography: "{typography.label}"
  score-block:
    backgroundColor: "{colors.accent}"
    typography: "{typography.display}"
---

# Design System: Hone

## Overview

**Creative North Star: "Paper on beige, one orange"** (the owner's binding references, 2026-11-28; they replace the Dial look).

Content sits in flat cream cards, outlined in ink, on a warm beige ground. One orange card carries the score, orange fills the primary action, and yellow marks what needs attention. Detailing is editorial and technical: thin line art, dotted rules, small mono labels, a serif display number. There are no shadows or gradients.

The app is always light (`NSApp.appearance` is set to aqua), so `Color.primary` is ink everywhere and native controls render in their light form.

Tokens live in `UI/Kit/Tokens.swift`, components in `UI/Kit/Components.swift`.

## Colors

- **Ground** (`ground`): the window, quick panel, sidebar and Settings background.
- **Paper** (`paper`): every ordinary block (editor, options, result, diagnosis, settings sections), one step lighter than the ground; also slider knobs and text on solid fills.
- **Ink** (`ink`): text on the accent.
- **Orange** (`accent`): the score block, the primary button and the brand diamond.
- **Yellow** (`highlight`): blocks that need attention (assumptions, errors).
- **Native accent** (`accent-native`): the AccentColor asset, a darker orange so white text on native selection passes WCAG AA.
- **Muted** (primary at 85%): secondary text on the ground and on paper. On orange and yellow use the primary colour.

### Rules
- **One orange block.** Only the score is an orange card; elsewhere orange is a button or the brand diamond.
- **Ink on colour.** Text is the primary colour (ink) or muted. Never white, orange or red. Status icons are ink too.
- **No red.** Errors are a yellow block with ink text and a warning icon.
- **Muted, not secondary.** Never the system `.secondary` or `.tertiary` for text.

## Typography

- **Display** (44pt system serif, tabular): the score.
- **Title** (`.title2` system serif, tabular): the score in the compact meter.
- **Headline** (`.headline`): "Hone" in the brand mark, sheet titles.
- **Button** (`.callout` medium): button labels.
- **Body / Body Mono** (13pt): text; prompts are monospaced.
- **Callout** (12pt): the score delta, hints.
- **Label** (`.caption` mono medium): section headers.

Text-field hints are drawn by `placeholder(_:when:)` in muted, because the macOS placeholder grey fails AA.

## Layout

A three-column native split on the ground: the history sidebar (200–240px), the input pane (minimum 340px) and the output pane (minimum 400px); the window is at least 1000 × 640. The quick panel is a fixed 560px column; Settings is 600 × 520.

The quick panel stacks a header (brand mark, provider), a "Selected text" block, then either an "Actions" grid of outlined buttons numbered 001 to 009, or the score, a result block titled with the action, and a footer with quiet actions left and the primary button right.

The input pane stacks a header row (action menu, count, Paste), the editor block, the options block and a footer with the provider name on the left and the primary button on the right. The output pane stacks blocks 12px apart: score, result, assumptions, diagnosis, changes, then Refine on the ground.

Blocks pad 16px inside. Label/value pairs are `OptionRow`s: muted label left, control right.

## Shapes

Blocks are continuous rounded rectangles at 8px with a 1px ink outline; buttons and chips at 6px. Outlines and line art are 1 to 1.5px in the primary colour. Rules are dotted. Nothing has a shadow.

## Components

- **`block(_:)`**: background fill (paper by default) at the block radius with a 1px ink outline. Callers add padding. Blocks enter by rising 10px and fading in.
- **`KitForm` / `KitSection`**: a settings page is a scrolling stack of sections on the ground; each section is a block with a `SectionHeader`, its rows, and an optional footnote under a dotted rule. Settings uses these instead of grouped Forms. Label a control with `OptionRow`: outside a Form, text fields and pickers show no label of their own.
- **`KitButtonStyle`** (`.kit`, `.kitProminent`): a small rounded rectangle, outlined, or filled orange with ink text for the one primary action of its area. Tints on hover, dips to 96% on press. Honors `controlSize`; disabled is 40% opacity. `.kit` is the default button style of the main window, quick panel and Settings.
- **`KitToggleStyle`** (`.kit`): the Techniques chips; outlined off, solid on, cross-fading between the two.
- **`SliderTrack`**: a hairline, a thick filled part and a round paper knob, with an optional tick. Shared by `KitSlider` and the score.
- **`KitSlider`**: drag anywhere on the track or use the arrow keys; the knob grows while held; VoiceOver sees a standard slider. Used for "Matching notes" in Settings.
- **`SectionHeader`**: a diamond, a mono label and a dotted rule to the trailing edge; an accessibility header.
- **`DottedRule`**: the dotted hairline, also used above section footnotes and the quick panel's footer.
- **`OptionRow`**: muted label left, value or control right.
- **`ContextChip`**: a small outlined rectangle with an SF Symbol, a middle-truncated name (max 280px) and a remove button labelled "Remove <name>".
- **`BrandMark`**: the orange diamond beside "Hone".
- **`ScoreMeter`** (signature): the orange block. A serif number and the delta "from B, +N" sit beside nested rings sharing a base point: the outer ring is 100, the solid ring is the score, a dashed ring is the score before. Below, a `SliderTrack` shows the same score with a tick at the before position. While running, the before ring and track wait at 45% opacity; when the after score lands, ring and knob sweep to it over 0.7s. Compact (quick panel) is one row without the track. One accessibility element: "Prompt score", "80 out of 100, up from 12" or "Pending".
- **Native, on purpose**: navigation split view and sidebar list, menu, segmented and radio pickers, checkboxes, `.roundedBorder` text fields, the TextEditor, the Settings tab bar, the icon picker in the action editor.

## Motion

- Layout changes: 0.22s smooth through `motion(_:)`, keyed on section presence so streamed text never animates chunk by chunk.
- Buttons, toggles and the slider knob: 0.18s snappy on hover, press, on/off and grab.
- Score: a 0.7s sweep of ring and knob, numeric-text transition on the number.
- All of it is removed under Reduce Motion.

## Do's and Don'ts

- **Do** put every group of content in a block and leave only chrome, the Refine row and footers on the ground.
- **Do** give each area exactly one `.kitProminent` action.
- **Do** use `Color.primary` and `Theme.muted` for text.
- **Do** route animation through `motion(_:)` or check Reduce Motion directly.
- **Don't** add shadows, gradients or solid divider rules.
- **Don't** use orange for a second block, or yellow for anything that does not need attention.
- **Don't** set text in orange, white-on-colour or red.
- **Don't** nest a block inside a block.
