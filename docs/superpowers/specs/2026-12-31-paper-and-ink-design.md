# Paper and Ink: design

Status: built on 31 Dec 2026 on the branch `paper-and-ink`, all of it, with most of what three readers of its
pictures, four reviewers and five independent readers found afterwards (what was left, and why, is in the plan's
last section). Run with it, on a Mac without a display: the build, both test targets, and the three picture
modes (`--render-windows` in all eight themes, `--render-overlay` in four, `--render-screenshots`). Nothing of
it had been seen on a display when this was written, and no dictation made with it. The text below is the
design as it was before the building. Where the app came out differently, a sentence that begins with "Built:"
says so; when and why is in the plan, under "Differed" of each phase and in its last section.

Before the building: for the owner to read, and for one builder to build from. What was
tried, in a copy outside the repo: the Kit with the new themes (its tests pass, with the four old themes
and without them), the shared pieces drawn into pictures in Paper, Ink and four of today's themes, the
type check of the whole app, and the 23 groups of `HookTests` that read the source. Three reviewers then read
both documents (last section but one). What was changed for them was type-checked and its numbers were
computed; no test was run with it. Not run at all: the app, its picture modes, the whole of `HookTests`. The plan with the code of every step is
`docs/superpowers/plans/2026-12-31-paper-and-ink.md`.

File and line numbers are `main` at 4ccd168. Short names: S = `app/Sources/OpenWhisperer`,
Kit = `app/Sources/OpenWhispererKit`, HT = `app/Tests/HookTests`, SC = `S/SettingsControls.swift`,
TO = `S/TranscriptionOverlay.swift`. "Themes of lines" are Auto Paper, Paper and Ink. "Themes of cards"
are the nine of today. A pt is a point.

## What was asked

The owner, 30 Dec 2026, after looking at the concept page:

> lets only do the app for now, I like the simplification,lighter frame and lines, fonts/ layout etc. go for it,
> I do not like the new symbols - change the existing 'Agents' symbol to a >|, but in the same style as now
>
> like the proposal, lets leave the old fonts behind us, and use the new ones

Then "no release yet" and "lets test it locally". On 31 Dec:

> right so we are adding themes, ok, probably, light/dark we do not need anymore? also the cream,champagne?

"we are adding themes, ok" is the ground for new themes beside the old ones, and not a new look for all of
them. "lets leave the old fonts behind us" has no limit in it, so the fonts are for every theme.

Asked about "A Paper/Ink theme that follows the Mac (Paper by day, Ink at night, as Auto Glass does for
glass)", he answered "2. yes". He has not confirmed in so many words that the four old themes go.

## In short

- **Three new themes:** Auto Paper, Paper (light) and Ink (dark). Solid, in the picker after the three
  glass themes. Auto Glass stays the default, and a stored theme is kept.
- **Their windows are drawn with lines:** one flat page, a line between two groups in place of cards, a
  line under the selected tab, thin edges on the controls, marks in the left margin, all text on one edge.
  Same rows, same words, same order.
- **New fonts in every theme:** Hanken Grotesk in place of Outfit, Fraunces stays for titles, and a value
  (a mode, a key, a port, a version) is set in the system's monospaced face.
- **The Agents symbol becomes >|** (`chevron.right.to.line`), in every theme. Built: with a gap between the
  two, a small drawing of our own (section 5).
- **The other nine themes change in the fonts, in that symbol, and in the room the new fonts need** (the
  tables in section 4), and in nothing else. Four of them were tried before the reviews (Auto Glass in light, Cream, Dark, Champagne): the shared pieces, drawn before and after the change to lines,
  gave the same files, byte for byte. Built: a few things more, each decided on 31 Dec: the logo (question 8) and the
  attention dot on its tab,
  the line that the tabs' words stand on (section 5), one sentence less under Light Glass and Dark Glass, no
  ligatures in the overlay (section 4), and the answer to Connect in setup, in a strip under the list (section 3).
- **Last, and easy to drop:** Light, Dark, Cream and Champagne leave, in one commit of its own.

## Intent and goals

The app's windows get the calm of the concept page, without a second app beside the first: one set of
rows, one set of controls, and one rule in the Kit that says how a window is put together.

**In:** the app's windows, the overlay's and the menu bar icon's colours and font, README, AGENTS.md,
`THIRD_PARTY_NOTICES.md`, the README's seven pictures.

**Not goals:** the website (its copies of the pictures stay as they are); a version, a release, a push;
new rules for the overlay; marks built from bars; new words or rows in Settings; Pastel and Sky.

**It has failed, even if it works, when** a theme of cards looks different in anything but the fonts,
the room they need and the Agents symbol; a text of Settings or first-run setup in Paper or Ink begins
anywhere but on the one edge; a tab has code of its own
for a theme; what is typed in a field is lost when the theme is changed; or a font that is missing goes
unnoticed.

Two limits to that. The one edge is that of Settings and of first-run setup: the small windows have no marks
and so no margin for them (section 3). And "the fonts" includes what they need: section 4 lists it.

## What binds this design

| Rule | Where from | What follows |
|---|---|---|
| What a theme is stands in exhaustive switches | AGENTS.md, Theming | `structure` is one, beside `isGlass` |
| Text never stands on bare glass | the same | a theme of lines is never glass; a check holds it |
| A window is see-through only through `paintGround` | `appWindowFailures()` | the new titlebar rule stands there too, and the window stays solid |
| `OWColor`'s tokens are computed, the look is observed | AGENTS.md | `drawsLines` comes from the observed look |
| No migration of `ui_theme` | AGENTS.md | nothing rewrites the file, in the last phase neither |
| The details of the controls follow the theme, not the glass | AGENTS.md, `appWindowFailures()` | the four tokens keep their first branch, the new one goes into the second |
| No info icon inside a view that can be disabled | `overlayInfoTipFailures()` | no row is wrapped in a new container |
| Integrations: no timer, no task, no publisher | `integrationSourceFailures()` | only modifiers are added there |
| macOS 14 and later | `Package.swift` | every modifier named here exists in macOS 14 |

## 1. What I would change in the lead's decisions

Nothing that can't be built. Five things are decided here because the brief leaves them open:

1. **The five lists with a fixed width become 128 pt wide in every theme** (they are 90 and 110). In the
   monospaced face "Right Option" is 89 pt, and with its arrows and padding 119. One width, so that their
   edges stand under each other.
2. **The symbols in the headers are ink, not gold, in Paper and Ink,** and 13 pt instead of 10. In the
   margin a symbol stands alone, and gold is kept for what is chosen and what can be done. A symbol in a row
   (General's two engines) is `inkSoft`, so that it weighs less than a title's.
3. **Green stays for "ready", "connected", a granted permission and the overlay when it is on.** The concept has
   it grey. The lead's D5 allows only what a palette can carry, and with green the marks say the same as in the
   other themes. Two must stay green in any case: the "Ready" dot has the colour of the overlay's badge, and
   in Advanced only the colour tells running from stopped. The rest could be grey with one new token: question 7.
4. **The concept's bar-built marks are not replaced by anything.** The app's own symbols go into the margin.
5. **All small buttons have the same grey fill in Paper and Ink,** as in the concept. Today those that ask for
   something ("Connect", "Reconnect", "Try Again") have a gold or orange fill; there only their words keep the colour.

## 2. The palettes

In `Kit/OWTheme.swift`, after `darkGlassPalette`. Auto Paper is the pair of them.

```swift
static let paperPalette = OWPalette(
    page: 0xFCFCFB, surface: 0xFCFCFB, line: 0xDEDEDC,
    ink: 0x17181A, inkSoft: 0x565B62, inkFaint: 0x5F656C,
    accent: 0xC8A672, accentDeep: 0x78581F, onAccent: 0x17181A,
    pillFill: 0xEEEEED, pickerBg: 0xFCFCFB, pickerBorder: 0xC6C7C5, checkboxBorder: 0x868A90,
    recording: 0xB02A2A, warn: 0x8E4E00, live: 0x2F7D46)

static let inkPalette = OWPalette(
    page: 0x0F1114, surface: 0x0F1114, line: 0x282C33,
    ink: 0xF4F2EE, inkSoft: 0xC2C5CA, inkFaint: 0x9A9FA7,
    accent: 0xD6B47E, accentDeep: 0xE8CB98, onAccent: 0x17181A,
    pillFill: 0x181B20, pickerBg: 0x0F1114, pickerBorder: 0x3A3F48, checkboxBorder: 0x757B84,
    recording: 0xFF8B80, warn: 0xF7AE5A, live: 0x6FD08C)
```

- **One page:** `page`, `surface` and `pickerBg` are one colour. `pillFill` is the one other ground.
- **`speaking` is not given,** so it is `live`: on the overlay's casing it already reaches 3:1.
- The gold and the three colours of state are those of Light Glass and Dark Glass.

**The formula** is the one in `OWThemeChecks`: a channel c is c/12.92 up to 0.03928, else
((c + 0.055)/1.055)^2.4; L = 0.2126 R + 0.7152 G + 0.0722 B; the ratio is (L1 + 0.05)/(L2 + 0.05). A see-through colour is
mixed with what is behind it first. "Black" and "white" are the page behind the overlay.

| Held today, in every theme | Paper | Ink | Needed |
|---|---|---|---|
| ink and page, distance in luminance | 0.96 | 0.88 | 0.35 |
| accent and onAccent, distance in luminance | 0.40 | 0.48 | 0.35 |
| ink on page | 17.31 | 16.91 | 4.5 |
| inkSoft on page (= surface) | 6.67 | 10.92 | 4.5 |
| inkFaint on page | 5.74 | 7.11 | 4.5 |
| accentDeep on page | 6.36 | 12.09 | 4.5 |
| warn on page | 6.31 | 10.05 | 4.5 |
| recording on page | 6.37 | 8.33 | 4.5 |
| inkSoft on a button (`pillFill` 0.7) | 6.11 | 10.29 | 4.5 |
| accentDeep on its own tint (0.14) | 5.21 | 9.04 | 4.5 |
| warn on its own tint (0.14) | 5.15 | 7.80 | 4.5 |
| overlay, ink on the text plate, black / white | 13.83 / 17.31 | 17.14 / 13.06 | 4.5 |
| overlay, accentDeep on the casing, black / white | 4.63 / 6.37 | 12.28 / 8.20 | 3 |
| overlay, inkSoft on the casing, black / white | 4.85 / 6.67 | 11.10 / 7.41 | 3 |
| overlay, recording on the casing, black / white | 4.63 / 6.38 | 8.46 / 5.65 | 3 |
| overlay, speaking (= live) on the casing, black / white | 3.59 / 4.94 | 10.13 / 6.76 | 3 |
| pause bar, recording on line | 4.86 | 6.18 | 3 |
| signs on the page: live | 4.94 | 9.97 | 3 |
| signs on the page: checkboxBorder | 3.38 | 4.43 | 3 |
| name in LED Bars, filled face, black / white | 15.17 / 17.31 | 17.41 / 7.59 | 4.5 |
| name in LED Bars on glass: one dark plate for all themes, over black / over white (not Paper / Ink) | 15.05 | 10.90 | 4.5 |

| New, held for the themes of lines only | Paper | Ink | Needed |
|---|---|---|---|
| ink on the strip with the tabs (`pillFill`) | 15.30 | 15.44 | 4.5 |
| inkSoft on the strip and on a button (`pillFill`) | 5.89 | 9.97 | 4.5 |
| accentDeep there: "Reconnect", and the line under the selected tab | 5.63 | 11.04 | 4.5 |
| warn there: "Connect", and the attention dot | 5.58 | 9.17 | 4.5 |
| recording there | 5.63 | 7.61 | 4.5 |
| on a button held down (`line`): inkSoft | 5.08 | 8.10 | 4.5 |
| the same: accentDeep | 4.85 | 8.96 | 4.5 |
| the same: warn | 4.81 | 7.45 | 4.5 |
| the same: recording | 4.86 | 6.18 | 4.5 |
| inkFaint on the strip | 5.07 | 6.49 | 4.5 |
| the window's title (black or white at 85%) on the strip | 13.37 | 12.69 | 4.5 |
| onAccent on accent, the button for the next step | 7.74 | 9.04 | 4.5 |
| ink on an error badge | 13.83 | 13.57 | 4.5 |

Below 3:1 and held by nothing, on purpose: `line` on the page (1.31 and 1.35) parts two groups that also
have space between them; `pickerBorder` on the page (1.65 and 1.79) is the edge of a list whose text and
arrows say what it is; `accent` on Paper's page (2.23) is a fill, and in the overlay's filled face the word
LOADING and the ends of the listening wave, as in the other light themes (Light Glass 2.14, Sky 1.52). That is
why the tick in an open list becomes `accentDeep` there. Two edges have to be seen, because nothing else says
what stands there: an empty checkbox's and a text field's. Both are `checkboxBorder`, and it is held.

**No existing palette check is loosened.** Two lists in `owThemeFailures()` name themes and grow by one:
those that follow the Mac (`[.autoGlass, .autoPaper, .cream]`). It stays honest because it is still an
exact list. New: Auto Paper is the pair of Paper and Ink, and the three follow the glass themes in the picker.

## 3. The structure rule

In `OWTheme`, after `isGlass`:

```swift
public enum Structure: Sendable, Equatable { case cards, lines }

public var structure: Structure {
    switch self {
    case .autoPaper, .paper, .ink: return .lines
    case .autoGlass, .lightGlass, .darkGlass, .cream, .light, .dark, .pastel, .champagne, .sky: return .cards
    }
}
```

**How the app reads it:** `ThemeManager.Look` gets `let structure`, filled from `theme.structure` in
`look(for:)`, and beside `isGlassTheme` stands
`static var drawsLines: Bool { shared.look.structure == .lines }`. The look is observed, so an open window
is drawn again when the theme changes. No view asks for a theme by name, and none asks `theme.structure`.

**The rule for writing it:** a theme changes a number or a colour, never the view. A branch
(`if drawsLines { A } else { B }`) makes SwiftUI throw one view away and make another, and what was typed
or open in it is lost. Five branches stand, and a check counts them. Four are around pieces that hold
nothing: the face of a card (two in `OWBackdrop`), the bar in a header, the Copy button. The fifth is the
port's field, whose style can't be chosen by a value: its text is kept above the branch, only the keyboard's
place in it would be lost.

**The measures** stand in one new file, `S/OWLines.swift`:

| Name | pt | What |
|---|---|---|
| `textEdge` | 52 | from the window's edge to where every text of Settings and first-run setup begins |
| `trailing` | 24 | from the end of a row to the other edge |
| `section` | 20 above, 23 below | around a group's rows |
| `markToText` | 21 | from the middle of a mark to its text |
| `corner` | 5 | a list, a field, a button |

**A mark in the margin** needs two modifiers, one on the mark and one on its row, with the row's own
spacing:

```swift
HStack(spacing: 8) {
    Image(systemName: "waveform").owMark(width: 16, spacing: 8)
    Text("Overlay")
}
.owMarkedRow(spacing: 8)
```

In a theme of lines the mark is 0 wide and moved to 21 pt left of the text, and the row begins 8 pt
further left, so the text falls on the edge. In a theme of cards the mark takes its 16 pt as today and the
row is unchanged. This works for rows aligned by centre, by top and by first baseline, and for a spinner.

### Every piece, and what it draws

"As today" means the same picture, apart from the font.

| Piece | In a theme of lines | In the nine others |
|---|---|---|
| Titlebar (`paintGround`, `OWBackdropFills`) | `titlebarAppearsTransparent = true`, no separator, `pillFill` under the title. `isOpaque` stays true | as today |
| `owTopStrip()` (new: tab bar, header of setup) | `pillFill`, one strip with the titlebar | `.owPlate()`, as today |
| `OWTabBar` | 63 high, as today. A 1 pt `line` under it. No pill. The selected tab: `ink`, and a 2 pt `accentDeep` line, 12 pt in from both sides of its tab, over the bar's line. Others `inkSoft`, `ink` under the pointer. Every symbol in a 17 pt high place, so the words are level | as today. The bar's line moves from an overlay to the background, so that the selected tab can draw over it: the same picture |
| Tabs' root (`OWSections`, new) | no gap between the groups; `SettingsView` pads 0 | gap 12 (10 in setup), pads 18 |
| `OWCard` | a section: 20 above, 52 left, 23 below, 24 right; text is 364 wide (376 on a card) | 12 and 14, as today |
| `OWCardFace` | one 1 pt `line` across the window, 1 pt above the section. No fill, corner, shadow. The first falls on the bar's own line; none under the last section | as today |
| `OWCardHeader` | no gold bar. The symbol in the margin (`OWSign`). Title Fraunces, same size, `ink` | as today |
| `OWSign` (new) | 13 pt, regular; `ink` in a header, `inkSoft` in a row (`inRow: true`) | 10 pt, semibold, `accentDeep`, as today |
| `OWInternalDivider` | 1 pt `line`, from the text edge to the right margin | 0.5 pt, as today |
| `OWPickerRow` | as today: label column 74 or 78, `inkSoft` | as today |
| `OWListFace` (new: the face of the three lists) | 26 high, corner 5, `page`, edge `pickerBorder`, arrows `inkFaint` | today's face: edge `listBorder`, arrows `listArrows` |
| Open searchable lists | as today, tick `accentDeep` (`OWColor.listTick`) | tick `accent` |
| `OWCheckbox` | 14 pt, corner 3, 8 pt to its text; empty: edge `checkboxBorder`; ticked: `accent`, edge `accentDeep`, tick `onAccent`. It is a control, so it stands on the text edge, not in the margin | 13, 4 and 5, as today |
| `OWSlider` | track 2 pt, `pickerBorder`, the filled part `accentDeep`, the knob as today | 4 pt, as today |
| `OWTextField` | 26 high, corner 5, `page`, edge `checkboxBorder` drawn inside | corner 6, as today |
| `PortField` | the app's own field, 70 wide, edge `checkboxBorder`; `recording` while the number is no port | the system's, as today |
| `OWRowButtonStyle` | 26 high, corner 5, `pillFill`, pressed `line`, for all three kinds; tinted and urgent keep the colour of their words | as today |
| `OWPrimaryButtonStyle` | corner 5 | corner 7 |
| `ModernStatusRow` | a bare 7 pt dot in the margin, no halo; the port is plain text | as today |
| `OWPermissionRow` | tick or triangle in the margin; no orange row, since the triangle and "Grant" say it; under the pointer `pillFill`, 6 pt past the text. The mark in the margin is not part of the button | as today |
| `OWStatusLine` | mark in the margin | as today |
| `InlineBadge` | as today | as today |
| `OWInfoTip` | `inkFaint` | `accentDeep` |
| Help bubbles, open menus | the system's own shape, as today | as today |
| Links ("Check now", "… available") | `ink`, underlined in `checkboxBorder` | as today |

**The two links.** `OWColor.link` is the system's blue in today's solid themes. In a theme of lines it is
`ink`, and `.underline(ThemeManager.drawsLines, color: OWColor.checkboxBorder)` says that it is one.

**What the tabs draw by hand.** The tabs hold no backgrounds and no edges of their own, only marks in rows
and three fixed gaps. Each gets the modifiers above, the colour of a value (section 4), and nothing else:

| File | What changes |
|---|---|
| `DictationTab` | the state's dot (no glow), Silence, Calibrating, "hold on" and Overlay: marks in the margin. The overlay's settings: no indent (24), 10 pt between them (6). The number of terms in `OWColor.value` |
| `VoiceTab` | its root, and the volume's number in `OWColor.value` |
| `AgentsTab`, `IntegrationsCard` | tick or circle in the margin, top-aligned as today |
| `AdvancedTab` | nothing but its root |
| `GeneralTab` | the logo 28 pt (40) in the margin; the version 6 pt lower, on the name's line, and like the engines' names in `OWColor.value`; the two engine rows and the banners' marks in the margin |

Built, after the pictures were read:
- **A mark stands on the name's line,** not in the middle of a row of two: the agents here and in setup, and the
  two models in Advanced. "Top-aligned as today" above was wrong: the agents' marks were in the middle, and
  on cards they still are.
- **General:** the logo is the four bare diamonds, 28 pt in a theme of lines and in 40 pt of room on a card. In a
  theme of lines 9 pt lie between the name and the description, which runs to the right edge.
- **"How you talk" and "Sound"** have an outline as their symbol in a theme of lines, like the other headers.
- **Advanced** has 8 pt on both sides of a line inside the section, and the play button of Voice ends on the right edge.

**First-run setup** (520 wide): header, strip and footer begin at 52 and end at 24. The header is the
`pillFill` strip; the dots are `accentDeep`, `accentDeep` 0.6 for the steps done (0.35 in a theme
of cards: on the flat strip that was 1.11:1 against a step to come, now 1.70) and `inkFaint` 0.3. The pane's title is
Fraunces 15 on the page, 20 pt from above and below, then the first section's line. **The plate behind that title
ends with the title in a theme of lines.** In a theme of cards it reaches 16 pt further on three sides, to cover the
page's margin; here there is no margin, and it would lie over the header and past the window's edge. Back stands on the
text edge, Next and Connect on the right one. The two other strips are the page's colour. Built: the title had
15 pt for a day, because the first pane scrolled with 20; since the sentences there stand nearer to their
labels it has 20 again, and no pane scrolls as it opens.

**After Connect,** in every theme (31 Dec, not in the first design). The answer stands in a strip of its own between
the list and the download strip, drawn as that one: a plate, the mark in the margin in a theme of lines and in the same
place as the download strip's on cards, the texts beside it. It takes its room from the list, so the window stays as it
is, and no code scrolls the page. The agents are sorted once, when the pane comes. First the answer came last on the
page, and the page was scrolled to it: that put another agent's Connect under the pointer. The numbers are in AGENTS.md.

**The small windows** (`owGlassCard`): in a theme of lines one 1 pt line under the titlebar's strip and no
card. They have no marks, so they have no margin for them: Vocabulary's text begins at 16 pt, the
instructions' and the events log's at 28, Record Voice & Text is centred, and the words of an error badge begin
6 pt inside its fill. That is meant so. Built: the instructions and the events log begin at 16 too, as the Copy
button under them does, and the badge is in Dictation, where its words begin at 58. Vocabulary: the editor has
the page's colour and a 1 pt `checkboxBorder` edge (`.scrollContentBackground(.hidden)`). Instructions and the
events log: the Copy button takes `OWRowButtonStyle`. Record Voice & Text: nothing.

**What can't be done as in the concept:** nothing was left out for SwiftUI's sake. Two things differ on
purpose: the marks (his word), and the edge of a text field, which the concept does not draw. What else of
the concept is not in this build is listed in section 10.

**Known, and left:** Try Again in setup is 26 pt high in a theme of lines and 27 on a card, so a setup window
that is open with a problem changes by 1 pt a line when the theme is changed. Built: every small button is at
least 26 pt high in a theme of lines, and with three problems the window is 566 pt high there and 570 on cards.

## 4. The fonts

**Files.** In: `app/Resources/HankenGrotesk-wght.ttf` (132,892 bytes, sha256
`813b3f8fa0965405669a89b38e51bbefd95eef6b8e20d1cb2d8c10cce062662f`) and
`app/Resources/licenses/HankenGrotesk-OFL.txt` (4,402 bytes, sha256
`e02ccb89a86839b22feff7872ff5cc355cc0f58318d29eee20e2cf83a612f16d`), from `github.com/google/fonts`, folder
`ofl/hankengrotesk`, commit `f7994199ffbeca6b96a96d252c381ff08938dc1b`. Out: `Outfit-VariableFont_wght.ttf`
and `licenses/Outfit-OFL.txt`. `build-dmg.sh` line 61 copies the new file; the licences folder is copied whole.
`registerBundledFonts` names `HankenGrotesk-wght` and `Fraunces`.

**The row in `THIRD_PARTY_NOTICES.md`,** in place of Outfit's:

> | The font Hanken Grotesk ("Copyright 2021 The Hanken Grotesk Project Authors (https://github.com/marcologous/hanken-grotesk)") | SIL Open Font License 1.1 (`HankenGrotesk-OFL.txt`) | `Contents/Resources/HankenGrotesk-wght.ttf`, the app's text font. |

**`OWFont`** (`S/Theme.swift`), the only place that names a font. Sizes in the windows are multiplied by
1.2 and rounded, as today.

| Helper | Face | For |
|---|---|---|
| `title(_:)`, `serif(_:)` | `Fraunces SemiBold` | the app's name, headers, setup's titles in a theme of lines |
| `body(_:)`, `caption(_:)` | `Hanken Grotesk` | everything else that is read |
| `value(_ size: CGFloat = 10)` | the system's monospaced, 12 pt | a value |
| `overlay(_:)`, new | `Hanken Grotesk`, not scaled. Built: without its ligatures | the overlay's five texts |
| `missingNote`, new | | nil, or which font is not there, and why that can be; the picture modes ask |

`mono(_:)` goes: `value()` took its one call. The one line that limits values to some themes:

```swift
private static var valuesAreMono: Bool { true }   // or: ThemeManager.drawsLines
```

With `false` a value is `body(size + 1)`, as today. "Hanken Grotesk" is the family's name in the file;
"HankenGrotesk" finds nothing, and SwiftUI says nothing.

**A value is what the user chose or the app measured, alone in its place.** One that does not stand in a list
also takes `OWColor.value` (new): `ink` in a theme of lines, where it stands out from grey text as in the
concept, and `inkSoft` as today in the others. Those are the port in a status row, the volume, the version, the
number of terms and the engines' names.

| Value | Call site |
|---|---|
| Every closed list: mode, key, silence, overlay style, face, rows kept, language, voice, length, when to speak, persona, theme, app | SC:163, SC:251, SC:426, now `OWListFace` |
| Custom app name | `OWTextField`, SC:744 |
| The server's port | `PortField`, SC:900 |
| `:8000` (`:local` stands in the port's place and is drawn like it) | `ModernStatusRow`, SC:637 |
| Volume | `VoiceTab` 102 to 106; `.monospacedDigit()` goes |
| Version | `GeneralTab` 230 to 233; `.monospacedDigit()` goes |
| Number of terms | `DictationTab` 315 to 317 |
| The engines' names in General | `GeneralTab` 252 to 257: `engineRow` takes `name` and `detail`, and joins two `Text`s. Built: in the themes of lines only; on a card the name stood in one grey sentence in two faces |

Not values: the rows of an open list, a number in a sentence ("Reachable on port 8000"), the second line of
a status row, who speaks in the overlay. The Vocabulary editor and the instructions keep the system's
monospaced body text they have.

**The overlay's own text:** the five `.custom("Outfit", size: n)` (TO:1463, 1573, 1609, 1688, 1712) become
`OWFont.overlay(n)`, same sizes. Built: Hanken Grotesk joins "->" and "<-" into arrows, and Outfit did not, so a
dictated "main->dev" was typed right and shown with an arrow. The overlay draws without them. **The menu bar's
menu** and every open menu are macOS's own and use its font.

**Line heights,** measured in SwiftUI (Hanken Grotesk / Outfit): 14 / 14 at 11 pt, 16 / 15 at 12, 17 / 16 at
13, 21 / 20 at 16. So in every theme a line of text and a button are up to 1 pt higher, and a tab or a pane
of setup is some points longer. The Settings window stays 440 x 620 under its tabs and scrolls as today.

**Widths at risk:**

| Where | What | Done |
|---|---|---|
| Five fixed lists in `DictationTab` | "Right Option" needs 119 of 90, "Theme colour" 119 of 110 | `OWListFace.width` = 128, all five |
| Longest persona | "Automatic (none for this voice)" 230 of 252 | fits |
| Longest voice | "English (US) · Michael (Male)" 215 of 224 | fits. Every list has `lineLimit(1)`: a longer value would end in "…", which no picture mode reports, so `valueWidthFailures()` measures all of them |
| "Dictations kept in view" beside its list | 131 pt | fits |
| Volume | "1.15×" 37 of 40 | fits |
| Second line of a status row in Advanced | the engine's name stands in the same line as sentences ("Loading…") | stays in Hanken Grotesk; it would fit |
| The speech model's line in General while it translates | "WhisperKit large-v3 (translating): …" 408 of 354 pt (351 before) | two lines, in every theme; nothing is lost |
| Record Voice & Text | 3 lines in a window made for 2 | side padding 24 to 20, every theme |
| Vocabulary's explanation | was the system's `.callout` | `OWFont.caption()`, every theme |
| Overlay's badge at 280 and wider | "Transcribing" 60.5 of the 62 pt beside the badge's sign | trailing padding 8 to 6; a new scene in the pictures (47) shows it |
| The instructions' button "Copy to Clipboard" | had no font of its own, so it was the system's | `OWFont.body(11)`, every theme |
| Who speaks, at 180 wide | room for the name 84 to 82 pt | still about 14 letters |

## 5. The Agents symbol

`chevron.right.to.line` (SF Symbols, macOS 13 and later) in place of `wand.and.stars`, in every theme. There
are two places, and no other in the app:

| Place | Size, weight, colour |
|---|---|
| `Settings/SettingsTab.swift:35`, the tab | 15 pt, regular, 13 x 15 pt drawn; the tab's own colour, as its neighbours |
| `Settings/AgentsTab.swift:21`, header "Coding agents" | as every header's: 10 pt semibold `accentDeep`, or 13 pt regular `ink` in a theme of lines |

It is 2 pt less high than the wand, so in the themes of cards the word "Agents" stands 1 pt higher, level with
"Voice".

**In Apple's drawing the tip of the > touches the |.** The owner typed the two with a gap between them, as a prompt
has it. Apple's is built because it is of one family with its neighbours ("in the same style as now"); one with a
gap would be a drawing of our own. Question 6. The words under the four symbols were never level in those themes, and that is left alone.

**Built, 31 Dec 2026: with the gap, and the words are level in every theme.** In the pictures Apple's read as a
mirrored K or a skip button and was the smallest of the four. `OWSymbol` draws Apple's `chevron.right` and beside
it a line of the same stroke and height, 2.3 to 2.5 pt apart. `OWSymbol.agents` is the one place that says which
of the two is drawn.

## 6. The overlay and the menu bar icon

**No new rule.** Both take the theme's palette through `OWColor` and `OverlayFace.ground`, as today. The
overlay reads neither `structure` nor `drawsLines`. Glass stays its default face.

- **Colours carry what they carry today:** red recording, green reading aloud, gold Hands-Free waiting,
  grey the rest. Gold in Paper is a dark brown-gold (`0x78581F`), as in Light Glass.
- **LED Bars, Graph and Curtain** keep their dark plate on glass; on the filled face they stand on Paper's or
  Ink's own page, as in every other solid theme but Cream.
- **The menu bar icon** is one colour, drawn by macOS. Nothing changes.
- **The Kit's checks** run over all themes, so they hold the new ones at once: the table in section 2.
- **Known limit:** on the filled face Paper is almost white and has no edge, so on a white page only its
  marks and text are seen, as in Light today.

## 7. Picture modes and checks

**The modes** need no new list: Auto Paper follows the Mac, so `WindowSnapshotMode.forms` draws it twice,
`autopaper-light-…` (Paper) and `autopaper-dark-…` (Ink). `scripts/screenshots.sh` reads the themes' names
from `OWTheme`; its cases must stay one to a line with nothing between them. `--render-overlay` gets a scene, 47:
the badge while it transcribes, at the smallest width that shows its word. New: each mode ends with an
error when a font is not found (`OWFont.missingNote`), in `SnapshotHome.enter` through `home.end(_:code:)`
and in `OverlaySnapshotMode.run`.

| Check | New or changed | Fails on |
|---|---|---|
| `owThemeFailures()`, Kit | changed | another list of themes that follow the Mac; Auto Paper not the pair of Paper and Ink; another order in the picker; a theme of lines the help text does not name |
| `owStructureFailures()`, Kit | new | another list of themes of lines; one that is glass; `surface` or `pickerBg` not the page; any pair of the second table under its number, the words on a button and on one held down included |
| `bundledFontFailures()`, HT | new | a font file not registered, not copied by `build-dmg.sh`; a font whose project is not named in one licence file and in its row of the notices; a picture mode that doesn't ask `missingNote`; a text in a style or size of the system's; a family name the files don't hold; `.custom(` or a monospaced face outside `OWFont` (two files excepted); any "Outfit" left |
| `valueWidthFailures()`, HT | new | a value, or a word on the overlay's badge, that is wider than its place: every choice of the lists, measured in its own font |
| `linesStructureFailures()`, HT | new | `drawsLines` not from the observed look; a view that asks for `structure` or for one theme by name, in a `case` too; another number of branches on `drawsLines` than is known (5); a tab whose cards are not in `OWSections`; a mark without its row, or with another spacing; a branch in `OWLines.swift`; a second face of a closed list; titlebar and tabs on two grounds |
| `appWindowFailures()`, HT | changed | the wand anywhere, or >| missing in one of its two places; the titlebar made see-through by anything but `glass \|\| drawsLines` |
| `bundledLicencesFailures()`, HT | changed | Hanken Grotesk's licence missing |

**Why the changed line in `appWindowFailures()` stays honest.** It read
`window.titlebarAppearsTransparent = glass`. That property says who draws under the title, the system or the
backdrop. What lets the desktop through is `isOpaque` and `backgroundColor`, and those two lines are held as before.

Before the reviews, fourteen faults were put into the copy one by one (a row without its modifier, a wrong family name, a file
that is not copied, the wand back in the tab, and so on): each was reported by the check meant for it. The checks that the reviews added were tried with
scripts only: their patterns on the source of every phase, their widths and copyright lines with the fonts themselves.
What they can't see: a row's modifier on the wrong stack of the same file, and a piece drawn past the window's
edge. The second is reported by the picture mode, and the plan now draws Auto Paper for it (step 5.9).

## 8. Documents

**AGENTS.md,** new, before "The windows are looked at in pictures too":

> **The themes of lines: Auto Paper, Paper and Ink** (the owner, 30 Dec 2026, of a concept page: "I like the simplification,lighter frame and lines, fonts/ layout etc. go for it"; the third one, which follows the Mac, on 31 Dec: "2. yes"). A window is one flat page: a line across it between two groups of settings in place of cards, a line under the selected tab in place of the filled pill, controls drawn with thin edges, and every mark in the left margin, so that in Settings and in first-run setup every text begins 52 pt from the edge. A small window has no marks, and so no such margin. The rows, their words and their order are those of every other theme.
> - **`OWTheme.structure` (Kit: `cards` or `lines`) says it,** the app asks `ThemeManager.drawsLines`, and the measures stand in `OWLines.swift`. What reads it: `OWCard`, `OWCardFace`, `OWCardHeader`, `OWSign`, `OWSections`, the tab bar, the controls of `SettingsControls.swift`, six tokens of `OWColor`, the titlebar, and first-run setup.
> - **One page, one other ground.** `page`, `surface` and `pickerBg` are one colour, so a control is told by its edge. `pillFill` is the other: a button, and the strip with the window's title and the tabs. Gold is what is chosen or ticked (the selected tab's line, a filled checkbox, the slider), setup's dots, the button for the next step, and the words or sign of what can be done ("Grant", "Reconnect", the play button). Every small button is the same grey: only its words have a colour, and `owStructureFailures()` holds them at 4.5:1 on it, held down too. The gold and the three colours of state are those of Light Glass and Dark Glass.
> - **Not seen on a display:** all of it. It was looked at in pictures drawn off screen. The first to tune: `line`, the gap of 20 and 23 pt around a section, and the size of the symbols in the margin (13 pt). A build made on this Mac records the SDK 14.0 and a release a newer one, and macOS 26 and later may draw the titlebar and its own controls differently for the two: what looks wrong there is looked at in a build from GitHub first.
>
> **The fonts** (the owner, 30 Dec 2026: "lets leave the old fonts behind us, and use the new ones"). Hanken Grotesk for all text, Fraunces for titles, and the system's monospaced face for a value, in every theme. `OWFont` (`Theme.swift`) is the only place that names a font.
> - **A value takes `OWFont.value()`:** what the user chose or the app measured, alone in its place (a mode, a key, a language, a port, a version, a count, the name of an engine). Not a number in a sentence, not the rows of an open list. `valuesAreMono` limits it to some themes in one line. A value that stands alone, not in a list, takes `OWColor.value` too: ink on the flat page, grey on a card. `valueWidthFailures()` (HookTests) measures every choice of the lists against its room: one that is cut ends in "…", and no picture reports that.
> - **The overlay's text takes `OWFont.overlay(_:)`,** which is not scaled with the windows.
> - **A font that is not found is never reported:** SwiftUI draws in the system's font. `bundledFontFailures()` (HookTests) holds the names against the files, the files against what is registered and what `build-dmg.sh` copies, and each file against its licence and its row in the notices, by the name of the project; the picture modes end with an error (`OWFont.missingNote`).
> - Through 2.3.0 the text font was Outfit. Hanken Grotesk's lines are up to 1 pt higher in the windows, so some windows are a few points longer; the overlay's name line is 14 pt in both.

New under "Don't undo", after "Every card is drawn by `OWCardFace`":

> - **What a theme of lines changes is a number or a colour, never another view** (`OWLines.swift`): a branch around a tab or a field throws away what is typed in it when the theme is changed. The branches there are stand around pieces that hold nothing, with one exception: the port's field, whose text `PortField` keeps above the branch. `linesStructureFailures()` counts them, so a new one is a decision.
> - **A mark beside a text takes `.owMark(width:spacing:)`, its row `.owMarkedRow(spacing:)`, with the same number.** In a theme of lines the mark takes no room and its row gives back the gap; in the others both change nothing. A new pane's groups stand in `OWSections`. `linesStructureFailures()` (HookTests) holds this, and that no view asks for a theme by name.
> - **A theme of lines is never glass:** its text stands on no card and no plate, and on glass that is the desktop (`owStructureFailures()`, Kit).
> - **The first section's line falls on the line under the tabs** (`OWCardFace` stands 1 pt higher), and the tab bar lies over the page (`.zIndex(1)`), or the selected tab's line is cut in half.

Changed sentences, in full in the plan's phase 7: the count and the list of themes (line 314), the backdrop
(316), `.owTopStrip()` (336), the controls' details (339), `structure` among the switches (346), contrast
(350), links (352), the name's room in the overlay (295), what `--render-windows` does outside a bundle (325), and the number of overlay scenes (249, with the fonts).

**README,** line 405: "Auto Paper · Paper · Ink" after Dark Glass; "Auto Glass, Auto Paper and Cream follow
the light and dark setting of the Mac, the others never change; in Auto Paper, Paper and Ink a window is one
flat page with thin lines in place of cards". Line 381: the accent colour is gold in Paper and Ink too. Line 610: 47
states. The seven pictures are drawn again, in Light Glass, for the new fonts and symbol. **No release
note:** a note belongs to a version, and the version is the owner's.

**`THIRD_PARTY_NOTICES.md`:** the row in section 4.

## 9. The last phase: four themes leave

One commit that can be dropped (`git revert` once anything follows it); everything before it works with all twelve.

- **Out:** `light`, `dark`, `cream`, `champagne` and their palettes. Left: Auto Glass, Light Glass, Dark
  Glass, Auto Paper, Paper, Ink, Pastel, Sky.
- **A stored one is read as its successor:** `light` and `champagne` as Paper, `dark` as Ink, `cream` as Auto
  Paper (`OWTheme.successors`, asked by `parse`). `ui_theme` is not rewritten.
- **What somebody else still reads stays:** Cream's dark palette is the dark plate of LED Bars, Graph and
  Curtain on glass, in every theme. It becomes `OWTheme.smokedPlate`, same values. Read in
  `OverlayFace.ground` and for the marquee (TO:1775). It is then no theme, so the loop over the themes no longer
  holds it: the block on LED Bars holds the pause bar on it too (3.74, needed 3).
- **Gone with Cream:** its rule that the filled overlay is dark in light mode too.
- **Red against green** on the wave: with Cream gone the range is 1.09 to 1.29:1, and AGENTS.md says so.
- **A copy with one of the four stored changes its look at the update:** Champagne's white cards on cream
  become Paper's flat page. That is the price, and why it waits for his word.

## 10. What can't be seen here, and what to look at first

**Not seen on a display:** all of it. This Mac has none. The pieces were looked at in pictures drawn off
screen; the whole windows will be, by the builder. No picture shows the real titlebar and its buttons, the
window's corners and shadow, open lists and menus, the pointer over a row, help bubbles, or a change of
theme while a window is open. Built: the whole windows were looked at in pictures, in all eight themes.

**A build from this Mac is not quite a release.** It records the SDK 14.0, a release a newer one, and macOS 26 and
later choose parts of an app's look by that, the titlebar and the system's own controls above all. What looks
wrong there is checked in a build from GitHub before it is changed. Built: `build-dmg.sh` and
`scripts/screenshots.sh` now write the SDK that was used into the app, so from then on both have the titlebar
and the controls of a release. The first test build, from 3b466a9, had not. The 14.0 is written by SwiftPM's
default build engine of Swift 6.4.2 (`swiftbuild`), with the Command Line Tools and with the full Xcode 27.2 alike,
so the function is for every build, a release's too.

**On the laptop, in this order:**

1. Settings → the logo tab → Themes → **Auto Paper.** The app opens in the theme you have now, and only the
   fonts and the Agents symbol are new there. Built: and the logo. Where Light or Champagne was chosen it opens in
   Paper, where Dark was in Ink, and where Cream was in Auto Paper.
2. Settings in Paper, then Ink: does the titlebar run into the strip with the tabs, with no band between?
3. Are the lines too faint, or too strong? (`line`: `0xDEDEDC`, `0x282C33`)
4. The five tabs, top to bottom: every text on one edge, the marks beside it. In Hands-Free too: those rows are in no picture.
5. The new font at its smallest, the grey lines under the rows, and the monospaced values.
6. The Agents symbol, in the tab and in the header: is this the >| you mean?
7. Auto Paper, with the Mac switched from light to dark while Settings is open.
8. One old theme he knows: is it as it was, apart from the font, >| and the logo?
9. The overlay in Paper on a white page, both faces.
10. Added after the pictures were read: the grey buttons in Ink (`pillFill`, 1.10:1 on the page). Are they seen as
    buttons, or do the wide ones need an edge?
11. Added after the clicks were tried: **Setup…** in the menu, the last step, Connect on one agent after the other. The
    answer comes in a strip under the list, and no row should move. Is the fourth agent, which the strip then covers,
    found by scrolling?

Two things he will see and should know: the app's logo is a white tile on Ink, as on Dark Glass (question 8), and
scrolling past the top moves the first line with the page. Built: the first is mended, the logo is the bare diamonds.

**Of the concept, not in this build:** the caller's name in the monospaced face in the overlay; a 1 pt edge around
the filled overlay; LED Bars in one green; the menu in Paper's colours (macOS draws it); a bare tick for a granted
permission (it stays in its disc); 12 pt around a line inside a section (10, and 8 in Permissions and Models);
grey marks (question 7); the four bare diamonds (question 8). The first four are the overlay's and the menu's,
where the lead's D5 allows no new rule. Built: the diamonds are in, in every theme.

## Reviewed

Three reviews of 31 Dec 2026: "buildable", "faithful" and "safe". Every MUST was checked against the code and was right.
No two of them contradict each other. The palettes did not change.

| Finding | |
|---|---|
| Buildable 1 (MUST), the plate behind setup's title | solved in section 3, First-run setup; plan, 5.6 and 5.9 |
| Buildable 2 (MUST), the certificate that is not here | solved in the plan, 9.2 |
| Buildable 3, what a build from this Mac records | solved in section 10; plan, 9.2; AGENTS.md |
| Buildable 4, `accent` is not only a fill | solved in section 2: the sentence. Not taken: another colour for LOADING, since it changes the overlay of every theme (D5) |
| Buildable 5, the edge of a field | solved in sections 2 and 3: `checkboxBorder` |
| Buildable 6, "in anything but the fonts" | solved in "In short", "Intent and goals" and section 4 |
| Buildable 7, no red edge for a wrong port | solved in section 3, `PortField`. No ring for the keyboard's place: the app's other field has none |
| Buildable 8, the exception among the branches | solved in sections 3 and 8 |
| Buildable 9, setup's dots | solved in section 3: 0.6 |
| Buildable 10, Try Again 26 and 27 pt | not taken: 1 pt, only with setup open, a problem in it and a change of theme; named in section 3 |
| Faithful 1 (MUST), coloured fills of the buttons | solved in sections 1, 2, 3 and 8 |
| Faithful 2 (MUST), 52 pt in the small windows | solved in "Intent and goals" and sections 3 and 8 |
| Faithful 3, the tip touches the bar | solved in sections 5 and 10, question 6 |
| Faithful 4, why green stays | solved in section 1, question 7 |
| Faithful 5, values in ink | solved in section 4: `OWColor.value` |
| Faithful 6, marks of the engine rows | solved in sections 1 and 3: `inRow` |
| Faithful 7, how to get to Paper | solved in section 10, step 1 |
| Faithful 8, the logo on Ink | solved in section 10, question 8 |
| Faithful 9, "hairlines", and the help text | solved in the plan, phase 1: "thin lines", and a sentence in `OWTheme.explanation` |
| Faithful 10, the engine's name in Advanced | solved in section 4: the true reason; it stays as it is |
| Faithful 11, what is left out of the concept | solved in section 10 |
| Faithful, on the reading of his words | solved in "What was asked" |
| Safe 1 (MUST), the plate, and no run of the new themes | solved with Buildable 1; plan, 5.9 and 7.3 |
| Safe 2 (MUST), the certificate | solved with Buildable 2 |
| Safe 3, things no picture shows | solved in section 7: `valueWidthFailures()`, scene 47; plan, 2.4, 5.1, 5.3, 6.2, 6.3. The scene is 280 wide, not 320: that is where the word appears |
| Safe 4, the button in the system's font | solved in section 4 and in `bundledFontFailures()`, section 7 |
| Safe 5, phase 2 does two things | solved in the plan: phases 2a and 2b |
| Safe 6, the overlay is looked at too late | solved in the plan, 0.4 and 2.4 |
| Safe 7, a wrong licence passes | solved in section 7, `bundledFontFailures()` |
| Safe 8, the pause bar after phase 8 | solved in section 9 |
| Safe 9, the font in the app that is made | solved in the plan, 9.2 |
| Safe 10, "that one symbol only" | solved with Buildable 6 |
| Safe 11, two rows of widths | solved in section 4 |
| Safe 12, what the structure check misses | solved in section 7: branches counted, `case`, `missingNote`. Not taken: a mark's row on the wrong stack of its file, which a pattern can't see; the pictures do |
| Safe 13, how to drop phase 8 later | solved in section 9 and the plan, phase 8 |
| Safe 14, more old themes compared | solved in the plan, 3.4, 4.2, 5.9: Dark Glass and Pastel |
| Safe 15, the words of `missingNote` | solved in the plan, 2.5 |
| Safe 16, two numbers in the documents | solved in section 9 (1.09 to 1.29) and section 8 (README, line 381) |

## Unresolved questions

1. Light, Dark, Cream, Champagne: retire? Meanwhile: yes, last commit, can be dropped.
2. Pastel and Sky too? Meanwhile: they stay.
3. The name "Auto Paper"? Meanwhile: as it is.
4. Monospaced values in every theme, or Paper and Ink only? Meanwhile: every theme (`OWFont.valuesAreMono`).
5. Header symbols in ink, or gold? Meanwhile: ink (`OWSign`).
6. Agents symbol: in Apple's >| the tip touches the bar. Right, or with a gap? Answered by the lead on 31 Dec,
   after the pictures were read: with a gap, in every theme. One constant (`OWSymbol.agents`) brings Apple's back.
7. Granted, connected, Overlay on: green, or grey as in the concept? Meanwhile: green.
8. The logo on Ink: the icon with its white tile, or the four bare diamonds? Answered by the owner on 31 Dec:
   "yes, bare diamond without the surrounding background frame... good catch". Built in every theme; he was asked
   about Paper and Ink, and that it holds for the others is the lead's reading.
