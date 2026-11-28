---
name: Hone
description: Colour blocks on black for prompts and selected text, on macOS.
colors:
  ground: "#0C0C0C"
  ink: "#0C0C0C"
  paper: "#F2F2EC"
  field-fill: "#DCE6DC"
  input-fill: "#A59CC4"
  score: "#F7EA3B"
  note: "#8B8215"
  accent: "#FF5126"
  accent-native: "#D4380D"
  muted: "primary at 85%"
typography:
  display:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "44px"
    fontWeight: 500
    fontFeature: "tnum"
  title:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 500
    fontFeature: "tnum"
  headline:
    fontFamily: "SF Pro, -apple-system, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 700
  tag:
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
    fontWeight: 400
rounded:
  block: "22px"
  pill: "9999px"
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
    rounded: "{rounded.block}"
    padding: "{spacing.pane}"
  button-pill:
    rounded: "{rounded.pill}"
    typography: "{typography.tag}"
  button-pill-prominent-on-ground:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.ink}"
  button-pill-prominent-on-block:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
  tag:
    rounded: "{rounded.pill}"
    typography: "{typography.tag}"
    padding: "4px 12px"
  score-block:
    backgroundColor: "{colors.score}"
    typography: "{typography.display}"
---

# Design System: Hone

## Overview

**Creative North Star: "Colour blocks on black"** (the owner's binding reference, 2026-11-28; it replaces the Dial look).

Every group of content sits in a flat, saturated, round-cornered block on a black ground. Text on blocks is ink. Actions are pills, section titles are outline tags, and the score is a display number in a yellow block. There are no shadows, gradients, borders around blocks or hairline rules: colour and the black gaps between blocks do the separating.

The app is always dark (`NSApp.appearance` is set to dark aqua). Inside a block the `block(_:)` modifier switches the colour scheme to light, so `Color.primary`, `Theme.muted` and native controls render as ink on colour without per-view colours.

Tokens live in `UI/Kit/Tokens.swift`, components in `UI/Kit/Components.swift`.

## Colors

- **Ground** (`ground`): the window, quick panel, sidebar and Settings background.
- **Ink / Paper** (`ink`, `paper`): text and fills on blocks; text on ink fills.
- **Mint** (`field-fill`): the result block and neutral groups (the options block). The palest surface.
- **Lavender** (`input-fill`): input blocks (the editor, the quick panel's source text, editor sheets) and "What changed".
- **Yellow** (`score`): the score block only.
- **Olive** (`note`): "What held it back". Too dark for muted text: full-strength text only.
- **Orange** (`accent`): the primary pill on the ground, the brand marker, and blocks that ask the user to act or report an error (Assumptions, error banner).
- **Native accent** (`accent-native`): the AccentColor asset, a darker orange so white text on native selection passes WCAG AA.
- **Muted** (primary at 85%): all secondary text, on the ground and on every block except olive. Lowest contrast is about 4.6:1 on orange.

### Rules
- **One colour, one job.** A block's colour says what it holds; do not pick colours for variety.
- **Ink on colour.** Text on a block is ink (or muted). Never white, never a second colour.
- **No red.** Errors are an orange block with ink text and a warning icon.
- **Muted, not secondary.** Never the system `.secondary` or `.tertiary` for text.

## Typography

The system face. Medium weight carries display numbers, tags and pills; hierarchy otherwise comes from size and muted versus primary.

- **Display** (44pt medium, tabular): the score.
- **Title** (`.title2` medium, tabular): the score in the compact meter.
- **Headline** (`.headline`): "Hone" in the brand mark, sheet titles.
- **Tag** (`.callout` medium): tags and pill labels.
- **Body / Body Mono** (13pt): text; prompts are monospaced.
- **Callout** (12pt): the score delta, hints.
- **Label** (`.caption`): metadata in muted.

Text-field hints are drawn by `placeholder(_:when:)` in muted, because the macOS placeholder grey fails AA.

## Layout

A three-column native split on the ground: the history sidebar (200–240px), the input pane (minimum 340px) and the output pane (minimum 400px); the window is at least 1000 × 640. The quick panel is a fixed 560px column; Settings is 600 × 520.

The input pane stacks a header row (action menu, count, Paste), the lavender editor block, the mint options block and a footer with the provider name on the left and the primary pill on the right. The output pane stacks blocks 12px apart: score, result, assumptions, diagnosis, changes, then Refine on the ground.

Blocks pad 16px inside. Label/value pairs are `OptionRow`s: muted label left, control right.

## Shapes

Blocks are continuous rounded rectangles at 22px. Pills, tags and chips are capsules; outlines are 1px in the primary colour. Nothing has a shadow.

## Components

- **`block(_:)`**: background fill at the block radius plus the light colour scheme inside. Callers add padding.
- **`PillButtonStyle`** (`.pill`, `.pillProminent`): outline capsule, or filled for the one primary action of its area (orange with ink text on the ground, ink with paper text on a block). Honors `controlSize`; disabled is 40% opacity. `.pill` is the default button style of the main window, quick panel and Settings.
- **`PillToggleStyle`** (`.pill`): the Techniques chips; outline off, filled on.
- **`Tag`**: a section title in an outline capsule; an accessibility header.
- **`OptionRow`**: muted label left, value or control right.
- **`ContextChip`**: a small outline capsule with an SF Symbol, a middle-truncated name (max 280px) and a remove button labelled "Remove <name>".
- **`BrandMark`**: the orange marker beside "Hone".
- **`ScoreMeter`** (signature): a yellow block with a "Score" tag, the display number, the muted delta "from B, +N" and a bar: a 1px line with a thick ink fill to the score. While running, the fill holds the before score at 45% opacity; when the after score lands it sweeps there over 0.7s and a 2px tick marks the before position. Compact (quick panel) puts tag, delta and number on one row. One accessibility element: "Prompt score", "80 out of 100, up from 12" or "Pending".
- **Native, on purpose**: navigation split view and sidebar list, menu and segmented pickers, `.roundedBorder` text fields, the TextEditor, Settings tabs and grouped Forms, the icon picker in the action editor.

## Motion

Layout changes use a 0.22s smooth animation through `motion(_:)`, keyed on section presence so streamed text never animates chunk by chunk. The score sweep is 0.7s. All animation is removed under Reduce Motion.

## Do's and Don'ts

- **Do** put every group of content in a block and leave only chrome, the Refine row and footers on the ground.
- **Do** give each area exactly one `.pillProminent` action.
- **Do** use `Color.primary` and `Theme.muted` for text so it follows the block's light scheme.
- **Do** route animation through `motion(_:)` or check Reduce Motion directly.
- **Don't** add shadows, gradients, borders around blocks or divider rules between them.
- **Don't** put muted text on olive, or any text in orange, white-on-colour or red.
- **Don't** use yellow outside the score.
- **Don't** nest a block inside a block.
