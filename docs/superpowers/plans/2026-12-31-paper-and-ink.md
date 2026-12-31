# Paper and Ink: plan

Built on 31 Dec 2026, every phase. What was mended after the first test build, and what is left before the
release, is the last section.

For one builder, on one worktree. The why, the numbers and the pieces are in
`docs/superpowers/specs/2026-12-31-paper-and-ink-design.md`; read it first. Every phase ends in a state
that builds, passes both test targets, and is one commit; phase 2 is two (2a and 2b).

**What was tried before this was written,** in a copy outside the repo:

- The first set of patches: the Kit's tests passed after the first and the last, and the 23 groups of
  `HookTests` that read the source passed after phases 2 to 8. Three reviewers then read them.
- The patches below are that set with the reviews' changes (design, "Reviewed"). They apply one after the
  other on `main` at 4ccd168. After each the app and both test targets type-check. The rules of the
  new checks were tried with scripts, not by running the checks.

**What was not tried:** the tests with these patches, any build, the app, and its pictures. So the gate of
each phase is the first real run, and the pictures in phases 2, 4, 5 and 6 are the first look at the real
windows. They may show what the patches got wrong. Then mend it in the same phase, and write in this file
what was changed and why.

## Checklist

**Before**
- [x] 0.1 Worktree is on branch `paper-and-ink`, at 4ccd168, with only the two documents new
- [x] 0.2 `$R`, `draw.sh` and the two shell functions are there
- [x] 0.3 `swift build` and both test targets pass before anything is changed
- [x] 0.4 "Before" pictures: Light Glass, Cream, Dark, each twice; the overlay in Light Glass
- [x] 0.5 The two documents are committed

**1. Kit: the themes, the rule, the checks**
- [x] 1.1 Patch 1 applied
- [x] 1.2 Kit tests pass, build passes, HookTests pass
- [x] 1.3 Each new check seen to fail once
- [x] 1.4 Commit

**2a. One face for the closed lists**
- [x] 2a.1 Patch 2a applied, build and tests pass
- [x] 2a.2 The three themes are the same as in 0.4
- [x] 2a.3 Commit

**2b. Fonts, in every theme**
- [x] 2.1 Font and licence in, Outfit's out
- [x] 2.2 Patch 2b applied, build passes
- [x] 2.3 Both test targets pass
- [x] 2.4 Pictures of Light Glass, Cream and Dark, beside those of 0.4; the overlay in Light Glass
- [x] 2.5 The picture mode ends with an error when the font is not there
- [x] 2.6 Each new check seen to fail once
- [x] 2.7 Commit

**3. The Agents symbol**
- [x] 3.1 Patch 3 applied, build and tests pass
- [x] 3.2 Looked at: the tab and the header, in Light Glass and Dark
- [x] 3.3 Commit
- [x] 3.4 The reference pictures for phases 4 to 6, drawn twice

**4. Lines: the shared pieces and the tab bar**
- [x] 4.1 Patch 4 applied, build and tests pass
- [x] 4.2 The five old themes are the same as in 3.4
- [x] 4.3 Auto Paper looked at: strip, tab bar, sections, controls
- [x] 4.4 Commit

**5. Every window, one after the other**
- [x] 5.1 Dictation
- [x] 5.2 Voice (nothing to change, looked at)
- [x] 5.3 Agents and Integrations
- [x] 5.4 Advanced (nothing to change, looked at)
- [x] 5.5 General
- [x] 5.6 First-run setup
- [x] 5.7 Vocabulary, instructions, Record Voice & Text
- [x] 5.8 The checks raised to 20 marks and 5 branches
- [x] 5.9 The five old themes are the same as in 3.4; Auto Paper draws 66 pictures and ends with 0; both test targets pass
- [x] 5.10 Commit

**6. The overlay and the picture modes**
- [x] 6.1 Patch 6 applied, build and tests pass
- [x] 6.2 Overlay looked at in Auto Paper, both faces; and in Light Glass for the font
- [x] 6.3 `scripts/screenshots.sh` in Auto Paper
- [x] 6.4 Commit

**7. Documents**
- [x] 7.1 Patch 7 applied (AGENTS.md, README)
- [x] 7.2 The README's seven pictures drawn again
- [x] 7.3 HookTests pass (they read the README)
- [x] 7.4 Commit

**8. Four themes leave (one commit that can be dropped)**
- [x] 8.1 Patch 8 applied, build and both test targets pass
- [x] 8.2 A stored `champagne`, `light`, `dark` and `cream` open in their successors
- [x] 8.3 Overlay in Light Glass is the same as before the phase
- [x] 8.4 Commit

**After**
- [x] 9.1 Report to the lead: commits, what differs from this plan, what was looked at
- [x] 9.2 (the lead) The test build: made, its own program run once, handed over

## Rules

- Work only in `/Users/rmt-ssh/dev/.wt/openwhisperer/paper-and-ink`. One agent builds there at a time.
- **Never** run the menu bar app, `--serve-tts`, or anything that loads WhisperKit. The program is run only
  with `--render-overlay`, `--render-windows` and `--render-screenshots`. No sound.
- Never sudo. Never read or write `~/Library/Application Support/OpenWhisperer`. Stop only programs you started.
- Never push, never bump the version, no release note.
- The builder downloads nothing. If the font's folder is gone, stop and tell the lead.
- **Commits:** the message goes into a file with the Write tool, then
  `git add <files> && git commit -q -F <file>`. Subject as given, a body with the why, no `Co-Authored-By`, last line
  `Claude-Session: 1ba3c798-809a-4091-bec1-eb657a6e7c75`. If a commit is blocked, report it and stop.

## Tools

```bash
WT=/Users/rmt-ssh/dev/.wt/openwhisperer/paper-and-ink
PLAN=$WT/docs/superpowers/plans/2026-12-31-paper-and-ink.md
R=<your scratchpad>/paper-pictures; mkdir -p "$R"     # never in the repo
export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk

# The patch of a phase, out of this file.
take() { awk -v n="$1" '$0 == "~~~~diff phase-" n { on = 1; next } $0 == "~~~~" { on = 0 } on' "$PLAN"; }
# Which pictures of folder 1 are not the same in folder 2.
same() { for f in "$1"/*.png; do cmp -s "$f" "$2/$(basename "$f")" || echo "differs: $(basename "$f")"; done; }
```

The shell forgets both between calls: put them into `$R/tools.sh` and begin each call with `. "$R/tools.sh"`.

`$R/draw.sh`, called as `bash "$R/draw.sh" windows|overlay <theme> <folder>` after `swift build`:

```bash
#!/bin/bash
# Draws the app's pictures from the debug build, in a home folder that holds only the theme.
set -euo pipefail
WT=/Users/rmt-ssh/dev/.wt/openwhisperer/paper-and-ink
mode=$1; theme=$2; out=$3
work="$(mktemp -d "${TMPDIR:-/tmp}/ow-draw.XXXXXX")"; trap 'rm -rf "$work"' EXIT
app="$work/draw.app/Contents"; home="$work/home"
mkdir -p "$app/MacOS" "$app/Resources" "$home/Library/Application Support/OpenWhisperer"
cp "$WT/app/.build/debug/OpenWhisperer" "$app/MacOS/"
cp "$WT/app/Resources/Info.plist" "$app/"
cp "$WT"/app/Resources/*.ttf "$WT/app/Resources/AppIcon.icns" "$app/Resources/"
printf '%s' "$theme" > "$home/Library/Application Support/OpenWhisperer/ui_theme"
rm -rf "$out"; mkdir -p "$out"
CFFIXED_USER_HOME="$home" "$app/MacOS/OpenWhisperer" "--render-$mode" "$out"
```

The program ends with 0 when no picture has a fault; else it says which, in the list too, and ends with 1.
A theme the app does not know is drawn as Auto Glass, without a word: read the first line of the list in
the folder (`theme: …`). A theme that follows the Mac is drawn twice, `-light` and `-dark`.

**The gate of every phase,** from `$WT/app`:

| Command | Must print |
|---|---|
| `swift build` | `Build complete!` |
| `swift run OpenWhispererKitTests` | `✅ OpenWhispererKit: all checks passed` |
| `swift run HookTests` (about a minute) | `✅ HookTests: all checks passed` |

A failure prints `❌` lines and ends with 1.

## Before

- **0.1** `git -C "$WT" status --short --branch` prints `## paper-and-ink` and the two new documents.
- **0.3** The gate.
- **0.4** For `lightglass`, `cream`, `dark`:
  `bash "$R/draw.sh" windows <theme> "$R/0-<theme>"`, 33 pictures each, Cream 66, and once more into
  `"$R/0b-<theme>"`. `same "$R/0-<theme>" "$R/0b-<theme>"` names the pictures that never come out the same
  twice (those with a spinner). Do the same with
  `overlay lightglass`, into `$R/0-overlay` and `$R/0b-overlay`. Write the names down.
- **0.5** `docs(plan): Paper and Ink, design and plan`

**Differed:** 0.4 names no picture. Each of the four sets was drawn six times and every picture was the same file
each time, those with a spinner too (`$R/unstable.txt`). A single letter can still get other soft edges when the
same run drew something else before it (seen between Ink and Auto Paper's dark half, a box of 5 x 20 px):
`$R/where.py A B` says where two pictures differ.

## Phase 1. Kit: the themes, the rule, the checks

**Files:** `Kit/OWTheme.swift`, `OWThemeChecks.swift`, `SubmitTriggerTests.swift` (the runner).
After it the three themes can be picked, and their windows still have cards.

- **1.1** `cd "$WT" && take 1 | git apply --check - && take 1 | git apply -`. Both print nothing.
- **1.2** The gate.
- **1.3** One at a time, run the Kit tests, undo: Ink's `inkFaint` to `0x5A5F66` (lines about inkFaint);
  Paper's `surface` to `0xFFFFFF` ("must be one colour"); Paper's `warn` to `0xA86400` ("warn on a button
  held down"); `.paper` moved to `.cards` ("Auto Paper, Paper and Ink, and no other theme").
- **1.4** `feat(theme): Auto Paper, Paper and Ink, and what a window is made of`

~~~~diff phase-1
diff --git a/app/Sources/OpenWhispererKit/OWTheme.swift b/app/Sources/OpenWhispererKit/OWTheme.swift
index 976e547..eeed6ab 100644
--- a/app/Sources/OpenWhispererKit/OWTheme.swift
+++ b/app/Sources/OpenWhispererKit/OWTheme.swift
@@ -56,6 +56,9 @@ public struct OWPalette: Sendable, Equatable {
 /// shows through it (`OWSurfaces`); in every other theme the windows are solid. Light Glass was the
 /// default of 2.2.1, Champagne from 2.0.1 to 2.2.0.
 ///
+/// **Auto Paper** is **Paper** or **Ink** in the same way (owner, 31 Dec 2026). The three are solid,
+/// and their windows are drawn with lines instead of cards (`structure`).
+///
 /// The order of the cases is the order of the picker, and the default leads it, as in the Mode
 /// pickers.
 ///
@@ -72,6 +75,9 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     case autoGlass = "autoglass"
     case lightGlass = "lightglass"
     case darkGlass = "darkglass"
+    case autoPaper = "autopaper"
+    case paper
+    case ink
     case cream
     case light
     case dark
@@ -89,6 +95,9 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         case .lightGlass: return "Light Glass"
         case .darkGlass: return "Dark Glass"
         case .autoGlass: return "Auto Glass"
+        case .autoPaper: return "Auto Paper"
+        case .paper: return "Paper"
+        case .ink: return "Ink"
         case .cream: return "Cream"
         case .light: return "Light"
         case .dark: return "Dark"
@@ -108,9 +117,9 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     /// `default:` stood here, and a new dark theme would silently have had light controls.
     public var appearance: Appearance {
         switch self {
-        case .autoGlass, .cream: return .followsSystem
-        case .darkGlass, .dark: return .dark
-        case .lightGlass, .light, .pastel, .champagne, .sky: return .light
+        case .autoGlass, .autoPaper, .cream: return .followsSystem
+        case .darkGlass, .ink, .dark: return .dark
+        case .lightGlass, .paper, .light, .pastel, .champagne, .sky: return .light
         }
     }
 
@@ -118,7 +127,25 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     public var isGlass: Bool {
         switch self {
         case .lightGlass, .darkGlass, .autoGlass: return true
-        case .cream, .light, .dark, .pastel, .champagne, .sky: return false
+        case .autoPaper, .paper, .ink, .cream, .light, .dark, .pastel, .champagne, .sky: return false
+        }
+    }
+
+    /// How a window is put together.
+    public enum Structure: Sendable, Equatable {
+        /// Every group of settings stands on a card of its own, on the page.
+        case cards
+        /// One flat page: a line across the window between two groups, no card, no shadow, and the
+        /// marks in the margin, so that every text begins on one edge.
+        case lines
+    }
+
+    /// Asked by the shared pieces the windows are made of, never by what a window says or does: the
+    /// rows, their words and their order are the same in every theme. Exhaustive, as `isGlass` is.
+    public var structure: Structure {
+        switch self {
+        case .autoPaper, .paper, .ink: return .lines
+        case .autoGlass, .lightGlass, .darkGlass, .cream, .light, .dark, .pastel, .champagne, .sky: return .cards
         }
     }
 
@@ -136,6 +163,12 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
             return "Near-black cards on smoked glass, edged in champagne gold. What is behind a window shows around them. Stays dark whatever your Mac is set to."
         case .autoGlass:
             return "Light Glass or Dark Glass, as your Mac is set."
+        case .autoPaper:
+            return "Paper or Ink, as your Mac is set."
+        case .paper:
+            return "Near-black text on flat paper, thin lines in place of cards. Stays light whatever your Mac is set to."
+        case .ink:
+            return "Warm white text on flat near-black, thin lines in place of cards. Stays dark whatever your Mac is set to."
         case .cream:
             return "The original warm cream and gold. Light or dark, as your Mac is set."
         case .light:
@@ -160,7 +193,8 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     /// Under the ⓘ of Settings → General → Themes.
     public static let explanation = "The colours of Settings, the app's other windows and the overlay. "
         + "In Light Glass, Dark Glass and Auto Glass, what is behind a window shows through it, and text stays on cards and plates of the theme's colour. "
-        + "Auto Glass and Cream follow your Mac's light and dark setting; every other theme never changes. "
+        + "In Auto Paper, Paper and Ink a window is one flat page, with thin lines in place of cards. "
+        + "Auto Glass, Auto Paper and Cream follow your Mac's light and dark setting; every other theme never changes. "
         + "With Reduce Transparency on in macOS, every window is filled."
 
     /// Parse a persisted value, falling back to the default for anything unrecognised so a
@@ -178,6 +212,9 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         case .lightGlass: return (Self.lightGlassPalette, Self.lightGlassPalette)
         case .darkGlass: return (Self.darkGlassPalette, Self.darkGlassPalette)
         case .autoGlass: return (Self.lightGlassPalette, Self.darkGlassPalette)
+        case .autoPaper: return (Self.paperPalette, Self.inkPalette)
+        case .paper: return (Self.paperPalette, Self.paperPalette)
+        case .ink: return (Self.inkPalette, Self.inkPalette)
         case .cream: return (Self.creamLight, Self.creamDark)
         case .light: return (Self.neutralLight, Self.neutralLight)
         case .dark: return (Self.neutralDark, Self.neutralDark)
@@ -223,6 +260,28 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         pillFill: 0x272B33, pickerBg: 0x1E222A, pickerBorder: 0x5F5748, checkboxBorder: 0x7F7969,
         recording: 0xFF8B80, warn: 0xF7AE5A, live: 0x6FD08C)
 
+    // Paper and Ink are one design: a flat page, near-black or warm white text on it, and lines. The
+    // page, a list and a field are one colour (`surface` and `pickerBg` are `page`), so what is a
+    // control is told by its edge. `pillFill` is the one other ground: a button, and the strip with the
+    // window's title and the tabs. The gold and the three colours of state are those of Light Glass and
+    // Dark Glass: `OWThemeChecks` had already found them readable as text on a light and a dark ground.
+
+    /// Paper: a page a shade off white, neutral greys, champagne gold.
+    static let paperPalette = OWPalette(
+        page: 0xFCFCFB, surface: 0xFCFCFB, line: 0xDEDEDC,
+        ink: 0x17181A, inkSoft: 0x565B62, inkFaint: 0x5F656C,
+        accent: 0xC8A672, accentDeep: 0x78581F, onAccent: 0x17181A,
+        pillFill: 0xEEEEED, pickerBg: 0xFCFCFB, pickerBorder: 0xC6C7C5, checkboxBorder: 0x868A90,
+        recording: 0xB02A2A, warn: 0x8E4E00, live: 0x2F7D46)
+
+    /// Ink: the same at night. Near-black, not black, and warm white text.
+    static let inkPalette = OWPalette(
+        page: 0x0F1114, surface: 0x0F1114, line: 0x282C33,
+        ink: 0xF4F2EE, inkSoft: 0xC2C5CA, inkFaint: 0x9A9FA7,
+        accent: 0xD6B47E, accentDeep: 0xE8CB98, onAccent: 0x17181A,
+        pillFill: 0x181B20, pickerBg: 0x0F1114, pickerBorder: 0x3A3F48, checkboxBorder: 0x757B84,
+        recording: 0xFF8B80, warn: 0xF7AE5A, live: 0x6FD08C)
+
     /// Open Whisperer's own identity, unchanged from 1.x.
     static let creamLight = OWPalette(
         page: 0xFAF7F1, surface: 0xFFFFFF, line: 0xDCCFB8,
diff --git a/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift b/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift
index 52d5473..faf2aed 100644
--- a/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift
+++ b/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift
@@ -54,13 +54,21 @@ func owThemeFailures() -> [String] {
             failures.append("OWTheme.\(theme.rawValue): must have a light page for light and a dark one for dark")
         }
     }
-    if OWTheme.allCases.filter({ $0.appearance == .followsSystem }) != [.autoGlass, .cream] {
-        failures.append("Auto Glass and Cream, and no other theme, follow the Mac's light and dark setting")
+    if OWTheme.allCases.filter({ $0.appearance == .followsSystem }) != [.autoGlass, .autoPaper, .cream] {
+        failures.append("Auto Glass, Auto Paper and Cream, and no other theme, follow the Mac's light and dark setting")
     }
     if OWTheme.autoGlass.palettes.light != OWTheme.lightGlass.palettes.light
         || OWTheme.autoGlass.palettes.dark != OWTheme.darkGlass.palettes.dark {
         failures.append("Auto Glass must be Light Glass on a light Mac and Dark Glass on a dark one")
     }
+    // The owner was asked on 31 Dec 2026 about "a Paper/Ink theme that follows the Mac", and said yes.
+    if OWTheme.autoPaper.palettes.light != OWTheme.paper.palettes.light
+        || OWTheme.autoPaper.palettes.dark != OWTheme.ink.palettes.dark {
+        failures.append("Auto Paper must be Paper on a light Mac and Ink on a dark one")
+    }
+    if Array(OWTheme.allCases.dropFirst(3).prefix(3)) != [.autoPaper, .paper, .ink] {
+        failures.append("Auto Paper, Paper and Ink must follow the three glass themes in OWTheme.allCases, in this order: it is the picker's")
+    }
     if OWTheme.allCases.filter(\.isGlass) != [.autoGlass, .lightGlass, .darkGlass] {
         failures.append("Auto Glass, Light Glass and Dark Glass, and no other theme, are glass")
     }
@@ -188,7 +196,7 @@ func owThemeFailures() -> [String] {
         failures.append("OWTheme has an empty summary")
     }
     // The themes the explanation names by label, and what the summaries promise about the Mac.
-    for theme in OWTheme.allCases where theme.isGlass || theme.appearance == .followsSystem {
+    for theme in OWTheme.allCases where theme.isGlass || theme.structure == .lines || theme.appearance == .followsSystem {
         if !OWTheme.explanation.contains(theme.label) {
             failures.append("OWTheme.explanation must name \(theme.label), as the picker does")
         }
@@ -297,6 +305,50 @@ func owSurfacesFailures() -> [String] {
     return failures
 }
 
+/// The themes whose windows are one flat page with lines (`OWTheme.structure`): which they are, and that
+/// what has no card under it can still be read and seen.
+func owStructureFailures() -> [String] {
+    var failures: [String] = []
+    if OWTheme.allCases.filter({ $0.structure == .lines }) != [.autoPaper, .paper, .ink] {
+        failures.append("Auto Paper, Paper and Ink, and no other theme, are drawn with lines in place of cards")
+    }
+    for theme in OWTheme.allCases where theme.structure == .lines {
+        // On glass a text needs a card or a plate under it, and lines are neither.
+        if theme.isGlass { failures.append("OWTheme.\(theme.rawValue): a theme of lines can't be glass, its text would stand on the desktop") }
+        for (name, p) in [("light", theme.palettes.light), ("dark", theme.palettes.dark)] {
+            let at = "OWTheme.\(theme.rawValue) [\(name)]"
+            // One page: a card, a list or a field of another colour would be a box again.
+            if p.surface != p.page || p.pickerBg != p.page {
+                failures.append("\(at): page, surface and pickerBg must be one colour, the flat page")
+            }
+            let isDark = relativeLuminance(p.page) < 0.2
+            // The titlebar's text is black at 85% in a light window, white in a dark one.
+            let title = mix(isDark ? 0xFFFFFF : 0x000000, over: p.pillFill, 0.85)
+            var pairs: [(String, Double, Double)] = [
+                ("ink on the strip of tabs", contrastRatio(p.ink, p.pillFill), 4.5),
+                ("inkFaint on the strip", contrastRatio(p.inkFaint, p.pillFill), 4.5),
+                ("the window's title on its strip", contrastRatio(title, p.pillFill), 4.5),
+                ("onAccent on the button for the next step", contrastRatio(p.onAccent, p.accent), 4.5),
+                ("ink on an error badge", contrastRatio(p.ink, mix(p.recording, over: p.page, OWTheme.tintOpacity)), 4.5),
+                // Signs: a tick in the margin, and the edge of an empty checkbox or of a field.
+                ("live on the page", contrastRatio(p.live, p.page), 3),
+                ("checkboxBorder on the page", contrastRatio(p.checkboxBorder, p.page), 3),
+            ]
+            // Every button is the same grey, a darker one while it is held down, and what it is for is said by
+            // the colour of its words. On the strip, inkSoft is a tab, accentDeep the line under the selected one
+            // and warn the attention dot.
+            for (word, color) in [("inkSoft", p.inkSoft), ("accentDeep", p.accentDeep), ("warn", p.warn), ("recording", p.recording)] {
+                pairs.append(("\(word) on a button and on the strip", contrastRatio(color, p.pillFill), 4.5))
+                pairs.append(("\(word) on a button held down", contrastRatio(color, p.line), 4.5))
+            }
+            for (pair, ratio, needed) in pairs where ratio < needed {
+                failures.append("\(at): \(pair) is \(String(format: "%.2f", ratio)):1, below \(needed):1")
+            }
+        }
+    }
+    return failures
+}
+
 /// The text the user has to read, where it is really drawn: a card, the window behind it, a
 /// button's or row's own tint. `accentDeep` is "Grant" and "Speaking...", `inkFaint` the grey
 /// explanations, `warn` the warnings and "Transcribing...", `recording` "Recording..." and errors.
diff --git a/app/Tests/OpenWhispererKitTests/SubmitTriggerTests.swift b/app/Tests/OpenWhispererKitTests/SubmitTriggerTests.swift
index a543f65..98ab608 100644
--- a/app/Tests/OpenWhispererKitTests/SubmitTriggerTests.swift
+++ b/app/Tests/OpenWhispererKitTests/SubmitTriggerTests.swift
@@ -42,6 +42,7 @@ struct KitTestRunner {
         failures += firstRunPaneFailures()
         failures += owThemeFailures()
         failures += owSurfacesFailures()
+        failures += owStructureFailures()
         failures += voiceServerStatusFailures()
         failures += attentionItemFailures()
         failures += setupModelsFailures()
~~~~

## Phase 2a. One face for the closed lists

**Files:** `SettingsControls.swift`. The three lists drew the same face three times. Now `OWListFace` draws it, with
the old font, the old widths and no new line limit, so no picture may change. That is why it is a commit of
its own: in 2b every letter changes, and pictures prove nothing about a rebuild there.

- **2a.1** `take 2a | git apply -`, then the gate.
- **2a.2** The three themes into `$R/2a-<theme>`: `same "$R/0-<theme>" "$R/2a-<theme>"` names only the pictures
  of 0.4. **Any other is a fault.**
- **2a.3** `refactor(ui): one face for the closed lists`

~~~~diff phase-2a
diff --git a/app/Sources/OpenWhisperer/SettingsControls.swift b/app/Sources/OpenWhisperer/SettingsControls.swift
index 678bdf6..4a38cd6 100644
--- a/app/Sources/OpenWhisperer/SettingsControls.swift
+++ b/app/Sources/OpenWhisperer/SettingsControls.swift
@@ -140,6 +140,30 @@ struct OWInternalDivider: View {
     }
 }
 
+// MARK: - OWListFace
+
+/// A closed list: what is chosen, and the arrows that say it opens. The three pickers share it.
+struct OWListFace: View {
+    let value: String
+
+    var body: some View {
+        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
+        HStack(spacing: 4) {
+            Text(value)
+                .font(OWFont.body(11))
+                .foregroundColor(OWColor.ink)
+            Spacer(minLength: 0)
+            Image(systemName: "chevron.up.chevron.down")
+                .font(.system(size: 8, weight: .medium))
+                .foregroundColor(OWColor.listArrows)
+        }
+        .padding(.horizontal, 7)
+        .padding(.vertical, 5)
+        .background(shape.fill(OWColor.pickerBg)
+            .overlay(shape.strokeBorder(OWColor.listBorder, lineWidth: 1)))
+    }
+}
+
 // MARK: - OWMenuPicker (custom SwiftUI dropdown — avoids dark AppKit NSPopUpButton)
 
 struct OWMenuPicker<T: Hashable>: View {
@@ -160,25 +184,7 @@ struct OWMenuPicker<T: Hashable>: View {
                 }
             }
         } label: {
-            HStack(spacing: 4) {
-                Text(currentLabel)
-                    .font(OWFont.body(11))
-                    .foregroundColor(OWColor.ink)
-                Spacer(minLength: 0)
-                Image(systemName: "chevron.up.chevron.down")
-                    .font(.system(size: 8, weight: .medium))
-                    .foregroundColor(OWColor.listArrows)
-            }
-            .padding(.horizontal, 7)
-            .padding(.vertical, 5)
-            .background(
-                RoundedRectangle(cornerRadius: 5, style: .continuous)
-                    .fill(OWColor.pickerBg)
-                    .overlay(
-                        RoundedRectangle(cornerRadius: 5, style: .continuous)
-                            .strokeBorder(OWColor.listBorder, lineWidth: 1)
-                    )
-            )
+            OWListFace(value: currentLabel)
         }
         .menuStyle(.button)
         .buttonStyle(.plain)
@@ -248,27 +254,7 @@ struct OWSearchablePicker: View {
         Button {
             showPopover.toggle()
         } label: {
-            HStack(spacing: 4) {
-                Text(currentLabel)
-                    .font(OWFont.body(11))
-                    .foregroundColor(OWColor.ink)
-                    .lineLimit(1)
-                Spacer(minLength: 0)
-                Image(systemName: "chevron.up.chevron.down")
-                    .font(.system(size: 8, weight: .medium))
-                    .foregroundColor(OWColor.listArrows)
-            }
-            .padding(.horizontal, 7)
-            .padding(.vertical, 5)
-            .background(
-                RoundedRectangle(cornerRadius: 5, style: .continuous)
-                    .fill(OWColor.pickerBg)
-                    .overlay(
-                        RoundedRectangle(cornerRadius: 5, style: .continuous)
-                            .strokeBorder(OWColor.listBorder, lineWidth: 1)
-                    )
-            )
-            .contentShape(Rectangle())
+            OWListFace(value: currentLabel).lineLimit(1).contentShape(Rectangle())
         }
         .buttonStyle(.plain)
         .popover(isPresented: $showPopover, arrowEdge: .bottom) {
@@ -423,27 +409,7 @@ struct OWAppPicker: View {
         Button {
             showPopover.toggle()
         } label: {
-            HStack(spacing: 4) {
-                Text(currentLabel)
-                    .font(OWFont.body(11))
-                    .foregroundColor(OWColor.ink)
-                    .lineLimit(1)
-                Spacer(minLength: 0)
-                Image(systemName: "chevron.up.chevron.down")
-                    .font(.system(size: 8, weight: .medium))
-                    .foregroundColor(OWColor.listArrows)
-            }
-            .padding(.horizontal, 7)
-            .padding(.vertical, 5)
-            .background(
-                RoundedRectangle(cornerRadius: 5, style: .continuous)
-                    .fill(OWColor.pickerBg)
-                    .overlay(
-                        RoundedRectangle(cornerRadius: 5, style: .continuous)
-                            .strokeBorder(OWColor.listBorder, lineWidth: 1)
-                    )
-            )
-            .contentShape(Rectangle())
+            OWListFace(value: currentLabel).lineLimit(1).contentShape(Rectangle())
         }
         .buttonStyle(.plain)
         .popover(isPresented: $showPopover, arrowEdge: .bottom) {
~~~~

## Phase 2b. Fonts, in every theme

**Files:** the font and its licence, `build-dmg.sh`, `THIRD_PARTY_NOTICES.md`, `Theme.swift`, `SettingsControls.swift`,
three tabs, the overlay's five texts, three small windows, two picture modes, `BundledFontChecks.swift` and
`ValueWidthChecks.swift` (new), the number of overlay scenes in AGENTS.md and README.

- **2.1**
  ```bash
  F=/private/tmp/claude-502/s/420521327493/scratchpad/paper/font-download
  cd "$WT/app/Resources"
  cp "$F/HankenGrotesk-wght.ttf" . && cp "$F/OFL.txt" licenses/HankenGrotesk-OFL.txt
  shasum -a 256 HankenGrotesk-wght.ttf licenses/HankenGrotesk-OFL.txt
  git rm -q Outfit-VariableFont_wght.ttf licenses/Outfit-OFL.txt
  ```
  It must print `813b3f8fa0965405669a89b38e51bbefd95eef6b8e20d1cb2d8c10cce062662f` and
  `e02ccb89a86839b22feff7872ff5cc355cc0f58318d29eee20e2cf83a612f16d`.
- **2.2, 2.3** `take 2b | git apply -`, then the gate. `grep -rn Outfit app/Sources app/build-dmg.sh THIRD_PARTY_NOTICES.md` finds nothing.
- **2.4** The three themes into `$R/2-<theme>`, beside `$R/0-<theme>`. Look at Dictation, Voice, General,
  Advanced, the four panes of setup, `recording`, `vocabulary` and `instructions`:
  - labels in Hanken Grotesk, values monospaced, titles as before; no text in the system's own font, the
    button "Copy to Clipboard" included;
  - the five short lists 128 wide, right edges under each other;
  - `recording`: the explanation in two lines, nothing cut;
  - `settings-general-translation-…`: the line of the speech model takes two lines, in every theme. That is no fault;
  - heights: a tab or pane a few points longer. The mode itself ends with an error for a view that is cut off.

  Whether the longest values fit is in no picture (they show Ctrl, Heart and "Automatic (American)"):
  `valueWidthFailures()` measures them.
  Then `overlay lightglass` into `$R/2-overlay`, beside `$R/0-overlay`: 47 pictures, exit 0. Scene 47 is the
  one with the longest word on the badge, "Transcribing", whole.
- **2.5** Copy `draw.sh` without its `*.ttf` and run it: exit 1, no picture, and
  `the font Hanken Grotesk and Fraunces SemiBold is not there: run it from the app's bundle, or the name in OWFont is wrong`.
- **2.6** One at a time, run HookTests, undo: `OWListFace.width` to 110 ("would be cut"); Fraunces' licence copied over
  `HankenGrotesk-OFL.txt` ("one file in Resources/licenses must hold that name"); `.font(.callout)` on a text ("in
  the system's font").
- **2.7** `feat(ui): Hanken Grotesk for text, monospaced values, Outfit out`

**Differed:** the mode ended with 1 in 2.4, in every theme: `settings-advanced-problems` and
`settings-advanced-translation-not-downloaded` did not fill their windows. Their content was 704.5 and 705.5 pt high, a
window has whole points only and centres the rest, and with that half point above the content the backdrop stopped
under the titlebar. Mended in `OWBackdrop.swift`: `WholePoints` in `owWindowBackdrop()` gives the content whole points
(a check in `appWindowFailures()`, a point under "Don't undo" in AGENTS.md). It also takes away the line one pixel high
that AGENTS.md had as known. Up to 15 pictures of a theme moved by half a point through it, no window changed its size.
**Differed:** the patch of phase 7 was brought up to these two lines of AGENTS.md, so that it applies. Tried: 3 to 8
apply one after the other.
**Differed:** no picture shows the speech model's line of General on two lines. In the `-translation-` pictures the
name is read from a file that the pictures' home folder does not have, so they show the normal model, on one line. The
long name was put in by hand once and looked at.

~~~~diff phase-2b
diff --git a/AGENTS.md b/AGENTS.md
index 4d26ea1..3bea541 100644
--- a/AGENTS.md
+++ b/AGENTS.md
@@ -246,7 +246,7 @@ Why: on default settings the filterbank ran on every buffer of both taps and the
 
 ### The overlay (2.2.0)
 
-Rewritten on 26 Dec 2026 for the owner's requests: text that wraps ("I want to see the whole thing"), the smallest size by default, "show active only", glass, and "I cannot drag and drop the overlay". The rules are in the Kit (`OverlayFace`, `OverlayPresence`, `OverlayText`, `OverlayPlacement`, `OverlayBadge`, `OverlayWaveColour`, `OverlaySize`, `OverlayStyle`), the window and views in `TranscriptionOverlay.swift`. The build Mac has no display, so **the overlay is looked at in pictures:** `OpenWhisperer --render-overlay <folder>` (`OverlaySnapshotMode.swift`) builds the real window for 46 scenes and writes each as a PNG over a white, a black and a coloured page of sharp text, plus a list of the sizes. No window is shown and no setting is stored; the theme is the stored one. One that follows the Mac, as the default does, is drawn twice, light and dark, whatever the build Mac is set to (`WindowSnapshotMode.forms`, as in the two other modes; `pictureModeFailures()`, HookTests). The pictures show layout, sizes, wrapping and contrast. They do **not** show the system's glass (it does not draw off screen: the pictures carry its tint and no blur, the worst case for reading), nor motion, nor the pointer. **The glass itself, on a display, had not been seen when 2.2.0 was built**; the values marked "by eye" in `OverlayMetrics` and the tints in `OWGlass` (2.2.1: the windows use them too) are the first to tune. Run it after any change to the overlay's views, and look at the pictures.
+Rewritten on 26 Dec 2026 for the owner's requests: text that wraps ("I want to see the whole thing"), the smallest size by default, "show active only", glass, and "I cannot drag and drop the overlay". The rules are in the Kit (`OverlayFace`, `OverlayPresence`, `OverlayText`, `OverlayPlacement`, `OverlayBadge`, `OverlayWaveColour`, `OverlaySize`, `OverlayStyle`), the window and views in `TranscriptionOverlay.swift`. The build Mac has no display, so **the overlay is looked at in pictures:** `OpenWhisperer --render-overlay <folder>` (`OverlaySnapshotMode.swift`) builds the real window for 47 scenes and writes each as a PNG over a white, a black and a coloured page of sharp text, plus a list of the sizes. No window is shown and no setting is stored; the theme is the stored one. One that follows the Mac, as the default does, is drawn twice, light and dark, whatever the build Mac is set to (`WindowSnapshotMode.forms`, as in the two other modes; `pictureModeFailures()`, HookTests). The pictures show layout, sizes, wrapping and contrast. They do **not** show the system's glass (it does not draw off screen: the pictures carry its tint and no blur, the worst case for reading), nor motion, nor the pointer. **The glass itself, on a display, had not been seen when 2.2.0 was built**; the values marked "by eye" in `OverlayMetrics` and the tints in `OWGlass` (2.2.1: the windows use them too) are the first to tune. Run it after any change to the overlay's views, and look at the pictures.
 
 Don't undo:
 - **It never takes the keyboard.** A non-activating `NSPanel` that cannot become key (`OverlayPanel`), `hidesOnDeactivate = false`. Through 2.1 a click on it (to copy a line) made Open Whisperer the active app, and the next keys went nowhere.
diff --git a/README.md b/README.md
index 9c1b94e..d720910 100644
--- a/README.md
+++ b/README.md
@@ -607,7 +607,7 @@ cd app
 
 ### Pictures of the overlay and the windows
 
-`OpenWhisperer --render-overlay <folder>` draws the overlay in 46 states into PNG files, each over a white, a black and a coloured page, and exits. A theme that follows the Mac, as the default does, is drawn light and dark. No window is shown and no setting is changed. It works on a Mac without a display. The pictures show layout, sizes and contrast; they carry the glass's tint without its blur, and no motion.
+`OpenWhisperer --render-overlay <folder>` draws the overlay in 47 states into PNG files, each over a white, a black and a coloured page, and exits. A theme that follows the Mac, as the default does, is drawn light and dark. No window is shown and no setting is changed. It works on a Mac without a display. The pictures show layout, sizes and contrast; they carry the glass's tint without its blur, and no motion.
 
 `OpenWhisperer --render-windows <folder>` does the same for the windows, in the theme that is set: every Settings tab, every step of first-run setup, Custom Vocabulary, Record Voice & Text and the setup instructions of an agent, with a list of their sizes. A theme that follows the Mac is drawn light and dark. The glass itself is not in these pictures, neither its blur nor its tint: only the theme's colour that lies over it. No window is shown, no setting is changed, no permission is asked for, and no speech model or server is started. It ends with an error that names the picture when a window cuts off its content or is larger than it.
 
diff --git a/THIRD_PARTY_NOTICES.md b/THIRD_PARTY_NOTICES.md
index 0c67362..ed68452 100644
--- a/THIRD_PARTY_NOTICES.md
+++ b/THIRD_PARTY_NOTICES.md
@@ -16,7 +16,7 @@ The licence texts are in the app under `Contents/Resources/licenses/` unless a r
 | Pocket TTS 3.3.0 (Kyutai Labs, [`kyutai-labs/pocket-tts`](https://github.com/kyutai-labs/pocket-tts): the macOS arm64 program of its GitHub release v4.0.1) | MIT — its licence file ships beside it (`Contents/Resources/pocket/LICENSE-pocket-tts.txt`), with the licence notices of the Rust crates it is built from (`Contents/Resources/pocket/THIRD_PARTY_LICENSES-pocket-tts.txt`, generated from the release's `rust/Cargo.lock`) | `Contents/Helpers/pocket-tts`. Pinned by the release tarball's and the program's sha256 at build time (`app/build-dmg.sh`, held equal to `PocketTTS` in the Kit by `HookTests`), then signed with the app; used unmodified. Speaks English, Spanish, Italian, Portuguese, Dutch, German and French, one sentence per run, on the CPU, under macOS's sandbox (no network, no other program, no file written). The program is built from Rust crates, most MIT or Apache-2.0; per Estia's audit of the same build, 18 are MPL-2.0 (colored 3.1.1, option-ext 0.2.0, and symphonia 0.5.5 with its parts), their source on crates.io. |
 | The voice Heart (`app/Resources/pocket/heart.safetensors`, 8,652,024 bytes) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (Kyutai) and Apache-2.0 ([Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M), hexgrad) | A Pocket TTS voice state for the 100M English model: Kokoro-82M's voice af_heart, cloned once onto Pocket TTS with Kyutai's voice-cloning model (`kyutai/pocket-tts` at db04f0e6) and written out by Pocket TTS 3.3.0's `export-voice`. Made for Estia (local-assistant) and used here byte for byte. Kyutai's cloning model is not part of OpenWhisperer, which never downloads or runs it. Kokoro does not document what audio af_heart was trained on. Kyutai's prohibited uses (below) apply. Credit: Kyutai, Pocket TTS; hexgrad, Kokoro-82M. |
 | jq 1.8.2 | MIT, and the licences of the parts it includes (`jq-COPYING.txt`) | `Contents/Resources/jq`, used by the agent hooks to read and write JSON. |
-| The font Outfit ("Copyright 2021 The Outfit Project Authors (https://github.com/Outfitio/Outfit-Fonts)") | SIL Open Font License 1.1 (`Outfit-OFL.txt`) | `Contents/Resources/Outfit-VariableFont_wght.ttf`, the app's text font. |
+| The font Hanken Grotesk ("Copyright 2021 The Hanken Grotesk Project Authors (https://github.com/marcologous/hanken-grotesk)") | SIL Open Font License 1.1 (`HankenGrotesk-OFL.txt`) | `Contents/Resources/HankenGrotesk-wght.ttf`, the app's text font. |
 | The font Fraunces ("Copyright 2020 The Fraunces Project Authors (github.com/undercasetype/Fraunces)") | SIL Open Font License 1.1 (`Fraunces-OFL.txt`) | `Contents/Resources/Fraunces.ttf`, the app's heading font. |
 
 ## Swift packages (compiled in)
diff --git a/app/Sources/OpenWhisperer/AppDelegate.swift b/app/Sources/OpenWhisperer/AppDelegate.swift
index f7b5521..b8d41cc 100644
--- a/app/Sources/OpenWhisperer/AppDelegate.swift
+++ b/app/Sources/OpenWhisperer/AppDelegate.swift
@@ -56,7 +56,7 @@ class AppDelegate: NSObject, NSApplicationDelegate {
             _ = InstalledApps.all()
         }
 
-        // Register bundled fonts (Outfit body + Fraunces serif). Idempotent — also
+        // Register bundled fonts (Hanken Grotesk and Fraunces). Idempotent — also
         // registered in OpenWhispererApp.init() so faces exist before first layout.
         registerBundledFonts()
 
diff --git a/app/Sources/OpenWhisperer/ConfigManager.swift b/app/Sources/OpenWhisperer/ConfigManager.swift
index 80cb271..253f77d 100644
--- a/app/Sources/OpenWhisperer/ConfigManager.swift
+++ b/app/Sources/OpenWhisperer/ConfigManager.swift
@@ -515,6 +515,7 @@ struct InstructionView: View {
                     DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                 }) {
                     Label(copied ? "Copied!" : "Copy to Clipboard", systemImage: copied ? "checkmark" : "doc.on.doc")
+                        .font(OWFont.body(11))
                 }
                 Spacer()
             }
diff --git a/app/Sources/OpenWhisperer/OverlaySnapshotMode.swift b/app/Sources/OpenWhisperer/OverlaySnapshotMode.swift
index 31e65b4..254ebd7 100644
--- a/app/Sources/OpenWhisperer/OverlaySnapshotMode.swift
+++ b/app/Sources/OpenWhisperer/OverlaySnapshotMode.swift
@@ -23,6 +23,10 @@ enum OverlaySnapshotMode {
     @MainActor
     static func run(folder: String) -> Never {
         registerBundledFonts()
+        if let missing = OWFont.missingNote {
+            FileHandle.standardError.write(Data("render-overlay: \(missing)\n".utf8))
+            exit(1)
+        }
         let app = NSApplication.shared
         app.setActivationPolicy(.accessory)
 
@@ -211,6 +215,8 @@ enum OverlaySnapshotMode {
                   pause: 0.66),
             Scene(name: "46-led-bars-hands-free-pause", style: .ledBars, width: 220, height: 84, recorder: .recording,
                   mode: .handsFree, bands: sound, pause: 0.66),
+            // The longest word a badge has, at the smallest width that shows it.
+            Scene(name: "47-wide-transcribing", width: 280, recorder: .uploading),
         ]
     }
 
diff --git a/app/Sources/OpenWhisperer/RecordingWindow.swift b/app/Sources/OpenWhisperer/RecordingWindow.swift
index 4a07181..c832155 100644
--- a/app/Sources/OpenWhisperer/RecordingWindow.swift
+++ b/app/Sources/OpenWhisperer/RecordingWindow.swift
@@ -68,7 +68,8 @@ private struct RecordingPlaceholderView: View {
                 .multilineTextAlignment(.center)
                 .fixedSize(horizontal: false, vertical: true)
         }
-        .padding(24)
+        .padding(.horizontal, 20)   // at 24 the text takes a line more than the window has
+        .padding(.vertical, 24)
         // Explicit, not `maxHeight: .infinity` — NSHostingView propagates the view's intrinsic
         // size to the window, so an unbounded height made the window grow to ~855pt.
         .frame(width: 312, height: 152)
diff --git a/app/Sources/OpenWhisperer/Settings/DictationTab.swift b/app/Sources/OpenWhisperer/Settings/DictationTab.swift
index e60a06b..aa0e437 100644
--- a/app/Sources/OpenWhisperer/Settings/DictationTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/DictationTab.swift
@@ -87,7 +87,7 @@ struct DictationTab: View {
                             OWMenuPicker(selection: Binding(get: { selectedPTTKey },
                                                             set: { selectedPTTKey = $0; TriggerKey.choose($0) }),
                                          options: PTTKey.allCases.map { (id: $0, label: $0.label) })
-                                .frame(width: 90)
+                                .frame(width: OWListFace.width)
                         }
                     }
 
@@ -101,7 +101,7 @@ struct DictationTab: View {
                             Spacer()
                             OWMenuPicker(selection: $silenceThreshold,
                                          options: [3, 4, 5, 7, 10, 20].map { (id: $0, label: "\($0)s") })
-                                .frame(width: 90)
+                                .frame(width: OWListFace.width)
                                 .onChange(of: silenceThreshold) { _, newValue in
                                     try? String(newValue).write(to: Paths.silenceThreshold, atomically: true, encoding: .utf8)
                                     dictationManager.recorder.silenceThresholdSeconds = TimeInterval(newValue)
@@ -193,7 +193,7 @@ struct DictationTab: View {
                             (id: OverlayStyle.curtain.rawValue, label: "Curtain"),
                         ]
                     )
-                    .frame(width: 110)
+                    .frame(width: OWListFace.width)
                 }
 
                 overlaySettings
@@ -223,7 +223,7 @@ struct DictationTab: View {
                     ),
                     options: OverlayFace.allCases.map { (id: $0.rawValue, label: $0.label) }
                 )
-                .frame(width: 110)
+                .frame(width: OWListFace.width)
                 .dimmed(off)
             }
             if !off, let note = overlay.face.filledNote(reduceTransparency: overlay.reducesTransparency) {
@@ -250,7 +250,7 @@ struct DictationTab: View {
                     ),
                     options: (0...OverlayText.maxPinned).map { (id: $0, label: OverlayText.pinnedOption($0)) }
                 )
-                .frame(width: 110)
+                .frame(width: OWListFace.width)
                 .dimmed(off || keptNote != nil)
             }
             if !off, let keptNote { overlayNote(keptNote) }
@@ -313,7 +313,7 @@ struct DictationTab: View {
                         .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
                     if count > 0 {
                         Text("\(count) term\(count == 1 ? "" : "s")")
-                            .font(OWFont.body(11))
+                            .font(OWFont.value())
                             .foregroundColor(OWColor.inkSoft)
                     }
                     Button("Edit…") { VocabularyWindow.show() }
diff --git a/app/Sources/OpenWhisperer/Settings/GeneralTab.swift b/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
index ae48448..b1d5c87 100644
--- a/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
@@ -228,9 +228,8 @@ struct GeneralTab: View {
                     Spacer(minLength: 6)
                     VStack(alignment: .trailing, spacing: 2) {
                         Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
-                            .font(OWFont.body(11))
+                            .font(OWFont.value())
                             .foregroundColor(OWColor.inkSoft)
-                            .monospacedDigit()
                         if let release = updates.available {
                             Button("\(release.version) available") { updates.openReleasePage() }
                                 .buttonStyle(.link)
@@ -251,10 +250,12 @@ struct GeneralTab: View {
                 // copy in this card has already shipped stale once.
                 engineRow(icon: "waveform",
                           title: "Speech to text",
-                          detail: "\(dictationManager.speechModel.displayName): on this Mac, \(SettingsData.supportedLanguages.count) languages")
+                          name: dictationManager.speechModel.displayName,
+                          detail: "on this Mac, \(SettingsData.supportedLanguages.count) languages")
                 engineRow(icon: "speaker.wave.2",
                           title: "Text to speech",
-                          detail: "Pocket TTS: \(TTSVoiceRegistry.allVoices.count) voices across \(TTSVoiceRegistry.languageCount) languages, on the CPU")
+                          name: "Pocket TTS",
+                          detail: "\(TTSVoiceRegistry.allVoices.count) voices across \(TTSVoiceRegistry.languageCount) languages, on the CPU")
 
                 OWInternalDivider()
 
@@ -266,7 +267,7 @@ struct GeneralTab: View {
         }
     }
 
-    private func engineRow(icon: String, title: String, detail: String) -> some View {
+    private func engineRow(icon: String, title: String, name: String, detail: String) -> some View {
         HStack(alignment: .top, spacing: 8) {
             Image(systemName: icon)
                 .font(.system(size: 10, weight: .semibold))
@@ -276,8 +277,7 @@ struct GeneralTab: View {
                 Text(title)
                     .font(OWFont.body(11))
                     .foregroundColor(OWColor.ink)
-                Text(detail)
-                    .font(OWFont.caption(11))
+                (Text(name).font(OWFont.value()) + Text(": " + detail).font(OWFont.caption(11)))
                     .foregroundColor(OWColor.inkSoft)
                     .fixedSize(horizontal: false, vertical: true)
             }
diff --git a/app/Sources/OpenWhisperer/Settings/VoiceTab.swift b/app/Sources/OpenWhisperer/Settings/VoiceTab.swift
index 7024575..694539a 100644
--- a/app/Sources/OpenWhisperer/Settings/VoiceTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/VoiceTab.swift
@@ -100,9 +100,8 @@ struct VoiceTab: View {
                             }
                             .help("How loud replies are read aloud. 1× is normal; higher may clip.")
                             Text(SettingsData.multiplierLabel(selectedVolume))
-                                .font(OWFont.body(11))
+                                .font(OWFont.value())
                                 .foregroundColor(OWColor.inkSoft)
-                                .monospacedDigit()
                                 .frame(width: 40, alignment: .trailing)
                         }
                         .frame(maxWidth: .infinity)
diff --git a/app/Sources/OpenWhisperer/SettingsControls.swift b/app/Sources/OpenWhisperer/SettingsControls.swift
index 4a38cd6..3ccaaf6 100644
--- a/app/Sources/OpenWhisperer/SettingsControls.swift
+++ b/app/Sources/OpenWhisperer/SettingsControls.swift
@@ -144,14 +144,20 @@ struct OWInternalDivider: View {
 
 /// A closed list: what is chosen, and the arrows that say it opens. The three pickers share it.
 struct OWListFace: View {
+    /// A list whose place is not the rest of its row. One width for all of them, so that their edges
+    /// stand under each other: the longest value, "Right Option", takes 119.
+    static let width: CGFloat = 128
+
     let value: String
 
     var body: some View {
         let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
         HStack(spacing: 4) {
             Text(value)
-                .font(OWFont.body(11))
+                .font(OWFont.value())
                 .foregroundColor(OWColor.ink)
+                .lineLimit(1)
+                .frame(minHeight: 16)   // 26 pt with the padding, whatever the font
             Spacer(minLength: 0)
             Image(systemName: "chevron.up.chevron.down")
                 .font(.system(size: 8, weight: .medium))
@@ -254,7 +260,7 @@ struct OWSearchablePicker: View {
         Button {
             showPopover.toggle()
         } label: {
-            OWListFace(value: currentLabel).lineLimit(1).contentShape(Rectangle())
+            OWListFace(value: currentLabel).contentShape(Rectangle())
         }
         .buttonStyle(.plain)
         .popover(isPresented: $showPopover, arrowEdge: .bottom) {
@@ -409,7 +415,7 @@ struct OWAppPicker: View {
         Button {
             showPopover.toggle()
         } label: {
-            OWListFace(value: currentLabel).lineLimit(1).contentShape(Rectangle())
+            OWListFace(value: currentLabel).contentShape(Rectangle())
         }
         .buttonStyle(.plain)
         .popover(isPresented: $showPopover, arrowEdge: .bottom) {
@@ -600,7 +606,7 @@ struct ModernStatusRow: View {
             Spacer()
 
             Text(":\(port)")
-                .font(OWFont.mono(10))
+                .font(OWFont.value())
                 .foregroundColor(OWColor.inkSoft)
                 .padding(.horizontal, 5)
                 .padding(.vertical, 2)
@@ -707,8 +713,9 @@ struct OWTextField: View {
     var body: some View {
         TextField(placeholder, text: $text)
             .textFieldStyle(.plain)
-            .font(OWFont.body(11))
+            .font(OWFont.value())
             .foregroundColor(OWColor.ink)
+            .frame(minHeight: 16)
             .padding(.horizontal, 7)
             .padding(.vertical, 5)
             .background(RoundedRectangle(cornerRadius: 6).fill(OWColor.pickerBg))
@@ -863,6 +870,7 @@ struct PortField: View {
             }
             TextField("", text: $text)
                 .textFieldStyle(.roundedBorder)
+                .font(OWFont.value())
                 .frame(width: 70)
                 .accessibilityLabel("Port")
                 .disabled(disabled)
diff --git a/app/Sources/OpenWhisperer/SnapshotHome.swift b/app/Sources/OpenWhisperer/SnapshotHome.swift
index f9350e9..88f6ef0 100644
--- a/app/Sources/OpenWhisperer/SnapshotHome.swift
+++ b/app/Sources/OpenWhisperer/SnapshotHome.swift
@@ -29,6 +29,7 @@ struct SnapshotHome {
         }
 
         registerBundledFonts()
+        if let missing = OWFont.missingNote { home.end(missing, code: 1) }
         NSApplication.shared.setActivationPolicy(.accessory)
         // Without a login session macOS hands out an empty icon; the logo is in Settings.
         if let logo = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:)) {
diff --git a/app/Sources/OpenWhisperer/Theme.swift b/app/Sources/OpenWhisperer/Theme.swift
index 9e8efc5..69a1cd0 100644
--- a/app/Sources/OpenWhisperer/Theme.swift
+++ b/app/Sources/OpenWhisperer/Theme.swift
@@ -116,7 +116,7 @@ private nonisolated(unsafe) var owFontsRegistered = false
 func registerBundledFonts() {
     guard !owFontsRegistered else { return }
     owFontsRegistered = true
-    for resource in ["Outfit-VariableFont_wght", "Fraunces"] {
+    for resource in ["HankenGrotesk-wght", "Fraunces"] {
         guard let url = Bundle.main.url(forResource: resource, withExtension: "ttf") else {
             NSLog("OpenWhisperer: bundled font missing: \(resource).ttf")
             continue
@@ -132,38 +132,40 @@ func registerBundledFonts() {
 // MARK: - Brand fonts
 
 enum OWFont {
-    /// Global type scale, applied inside every helper below so all ~90 call sites move
-    /// together — most pass an explicit size, so scaling here is the only single point that
-    /// reaches them.
-    ///
-    /// The windows had settled on 10–13pt against macOS's 13pt body default, which read as
-    /// cramped in windows that had space to spare. This is the one number to turn if it
-    /// wants to be more or less; nothing else needs touching.
-    ///
-    /// Scope note: the transcription overlay and the menubar draw their own text and use no
-    /// `OWFont`, so this deliberately does not touch the one surface that is always on
-    /// screen and most size-sensitive.
+    /// The families as `NSFont` and `Font.custom` know them. A name that is not found is not reported by
+    /// SwiftUI, which draws in the system's font instead: the picture modes ask (`missingNote`).
+    static let sans = "Hanken Grotesk"
+    static let serifFace = "Fraunces SemiBold"
+    static var missingNote: String? {
+        let missing = [sans, serifFace].filter { NSFont(name: $0, size: 12) == nil }
+        return missing.isEmpty ? nil : "the font \(missing.joined(separator: " and ")) is not there: run it from the app's bundle, or the name in OWFont is wrong"
+    }
+
+    /// Global type scale, applied inside every helper below but `overlay`, so all call sites move
+    /// together: most pass an explicit size, so scaling here is the only single point that reaches them.
     static let scale: CGFloat = 1.2
 
     /// Rounded to a whole point: fractional sizes make the bundled faces hint inconsistently
     /// between adjacent labels, which is more visible than the extra fidelity is worth.
     private static func scaled(_ size: CGFloat) -> CGFloat { (size * scale).rounded() }
 
-    /// Brand serif for the wordmark + titled headers. The bundled cut is a single SemiBold static
-    /// face (family "Fraunces SemiBold"), so the weight is intrinsic — no `.weight()` needed.
-    static func title(_ size: CGFloat = 15) -> Font {
-        .custom("Fraunces SemiBold", size: scaled(size))
-    }
-    static func serif(_ size: CGFloat = 15) -> Font {
-        .custom("Fraunces SemiBold", size: scaled(size))
-    }
-    static func body(_ size: CGFloat = 13) -> Font {
-        .custom("Outfit", size: scaled(size))
-    }
-    static func caption(_ size: CGFloat = 10) -> Font {
-        .custom("Outfit", size: scaled(size))
-    }
-    static func mono(_ size: CGFloat = 11) -> Font {
-        .custom("Outfit", size: scaled(size)).monospaced()
+    /// Titles, in the brand's serif. The bundled cut is a single SemiBold static face, so the weight is
+    /// intrinsic: no `.weight()` needed.
+    static func title(_ size: CGFloat = 15) -> Font { .custom(serifFace, size: scaled(size)) }
+    static func serif(_ size: CGFloat = 15) -> Font { .custom(serifFace, size: scaled(size)) }
+    /// Everything else that is read.
+    static func body(_ size: CGFloat = 13) -> Font { .custom(sans, size: scaled(size)) }
+    static func caption(_ size: CGFloat = 10) -> Font { .custom(sans, size: scaled(size)) }
+
+    /// A value: what the user chose or the app measured, alone in its place (a mode, a key, a language, a
+    /// port, a version, a count). Not a number inside a sentence. The system's monospaced face, a point
+    /// smaller than the label beside it, which makes the two look equally large.
+    static func value(_ size: CGFloat = 10) -> Font {
+        valuesAreMono ? .system(size: scaled(size), design: .monospaced) : body(size + 1)
     }
+    /// The one place that says in which themes. For the themes of lines only: `ThemeManager.drawsLines`.
+    private static var valuesAreMono: Bool { true }
+
+    /// The overlay's text. It is always on screen and small, so it is not scaled with the windows.
+    static func overlay(_ size: CGFloat) -> Font { .custom(sans, size: size) }
 }
diff --git a/app/Sources/OpenWhisperer/TranscriptionOverlay.swift b/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
index 649d98a..c976b36 100644
--- a/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
+++ b/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
@@ -1460,7 +1460,7 @@ struct OverlayView: View {
             if gripStart != nil {
                 // With no dictation yet, nothing else shows what the drag has set.
                 Text(OverlayText.pinnedLabel(overlay.transcriptLines))
-                    .font(.custom("Outfit", size: 10))
+                    .font(OWFont.overlay(10))
                     .foregroundColor(OWColor.ink)
                     .lineLimit(1)
                     .padding(.horizontal, 8)
@@ -1570,7 +1570,7 @@ private struct OverlaySpeakerLine: View {
             Text(verbatim: OverlaySpeaker.speaks)
                 .fixedSize()
         }
-        .font(.custom("Outfit", size: 11))
+        .font(OWFont.overlay(11))
         .foregroundColor(ink)
         .lineLimit(1)
         .padding(.horizontal, 6)
@@ -1606,7 +1606,7 @@ struct OverlayTopRow: View {
                                      theme: ThemeManager.shared.theme)
                         .padding(.top, 4)   // level with the first line of the message
                     Text(message)
-                        .font(.custom("Outfit", size: 11))
+                        .font(OWFont.overlay(11))
                         .lineSpacing(1)
                         .foregroundColor(OWColor.ink)
                         .multilineTextAlignment(.leading)
@@ -1685,10 +1685,10 @@ struct OverlayBadgeView: View {
                 .frame(width: OverlayMetrics.badgeSize, height: OverlayMetrics.badgeSize)
             if !word.isEmpty {
                 Text(word)
-                    .font(.custom("Outfit", size: 11))
+                    .font(OWFont.overlay(11))
                     .foregroundColor(OWColor.ink)
                     .lineLimit(1)
-                    .padding(.trailing, 8)
+                    .padding(.trailing, 6)
             }
         }
         .background(Capsule().fill(OWColor.page))
@@ -1709,7 +1709,7 @@ struct OverlayLineRow: View {
     var body: some View {
         Button(action: onTap) {
             Text(line.text)
-                .font(.custom("Outfit", size: 12))
+                .font(OWFont.overlay(12))
                 .lineSpacing(1)
                 .foregroundColor(OWColor.ink)
                 .multilineTextAlignment(.leading)
diff --git a/app/Sources/OpenWhisperer/VocabularyWindow.swift b/app/Sources/OpenWhisperer/VocabularyWindow.swift
index ba4b68b..a007a6c 100644
--- a/app/Sources/OpenWhisperer/VocabularyWindow.swift
+++ b/app/Sources/OpenWhisperer/VocabularyWindow.swift
@@ -56,7 +56,7 @@ private struct VocabularyEditorView: View {
     var body: some View {
         VStack(alignment: .leading, spacing: 10) {
             Text("One term per line. Transcripts are fuzzy-corrected against these. Handy for names, jargon, and product names the model mishears.")
-                .font(.callout)
+                .font(OWFont.caption())
                 .foregroundStyle(OWColor.inkSoft)
                 .fixedSize(horizontal: false, vertical: true)
 
diff --git a/q2b/app/Tests/HookTests/BundledFontChecks.swift b/app/Tests/HookTests/BundledFontChecks.swift
new file mode 100644
index 0000000..62dda65
--- /dev/null
+++ b/app/Tests/HookTests/BundledFontChecks.swift
@@ -0,0 +1,73 @@
+import CoreText
+import Foundation
+
+/// The app's fonts. A name that is not found is never reported: SwiftUI draws the text in the system's
+/// font, and the app builds, starts and passes every other check. So the names are held against the
+/// files here, and the files against what is registered and what is copied into the app.
+func bundledFontFailures() -> [String] {
+    var failures: [String] = []
+    let app = Hook.repoRoot.appendingPathComponent("app")
+    let resources = app.appendingPathComponent("Resources")
+    let sources = swiftFiles(in: app.appendingPathComponent("Sources/OpenWhisperer"))
+    let theme = sources.first { $0.name == "Theme.swift" }?.code ?? ""
+    let dmg = (try? String(contentsOf: app.appendingPathComponent("build-dmg.sh"), encoding: .utf8)) ?? ""
+    let notices = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)) ?? ""
+
+    let files = Set((try? FileManager.default.contentsOfDirectory(atPath: resources.path))?.filter { $0.hasSuffix(".ttf") || $0.hasSuffix(".otf") } ?? [])
+    let registered = Set(captures(#"for resource in \[([^\]]*)\]"#, in: theme).flatMap { captures(#""([^"]+)""#, in: $0[0]) }.map { $0[0] + ".ttf" })
+    let copied = Set(captures(#"\ncp "\$SCRIPT_DIR/Resources/([^"/]+\.[ot]tf)""#, in: dmg).map { $0[0] })
+    if files.isEmpty { failures.append("no font in app/Resources: the font check reads nothing") }
+    if registered != files { failures.append("registerBundledFonts registers \(registered.sorted()), app/Resources holds \(files.sorted())") }
+    if copied != files { failures.append("build-dmg.sh copies \(copied.sorted()), app/Resources holds \(files.sorted())") }
+
+    // What the files really hold: the families, and whose font it is. A licence of another font, or a row that
+    // names another one, is found by the project's name. Not by the whole line: Fraunces' file says 2020 and
+    // its licence 2018.
+    let folder = resources.appendingPathComponent("licenses")
+    let licences = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
+    var held: Set<String> = []
+    for name in files.sorted() {
+        let found = CTFontManagerCreateFontDescriptorsFromURL(resources.appendingPathComponent(name) as CFURL) as? [CTFontDescriptor] ?? []
+        held.formUnion(found.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String })
+        let copyright = found.first.flatMap { CTFontCopyName(CTFontCreateWithFontDescriptor($0, 12, nil), kCTFontCopyrightNameKey) as String? } ?? ""
+        guard let project = captures(#"The (.+? Project Authors)"#, in: copyright).first?.first else {
+            failures.append("\(name) doesn't say whose font it is (\"\(copyright)\"): its licence can't be checked")
+            continue
+        }
+        let own = licences.filter { (try? String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8))?.contains(project) == true }
+        let row = notices.components(separatedBy: "\n").first { $0.contains("`Contents/Resources/\(name)`") } ?? ""
+        if own.count != 1 || !row.contains(project) || !row.contains("`\(own[0])`") {
+            failures.append("\(name) is by \"\(project)\": one file in Resources/licenses must hold that name (\(own.sorted())), and its row in THIRD_PARTY_NOTICES.md must name both")
+        }
+    }
+    let asked = Set(captures(#"static let (?:sans|serifFace) = "([^"]+)""#, in: theme).map { $0[0] })
+    if asked.count != 2 || asked != held {
+        failures.append("OWFont asks for the families \(asked.sorted()), the files hold \(held.sorted()): the text would be drawn in the system's font")
+    }
+
+    for (name, code) in sources {
+        if name != "Theme.swift", code.contains(".custom(") {
+            failures.append("\(name) names a font: OWFont does that, so that a change of font reaches every text")
+        }
+        // A text in a style or a size of the system's is in the system's font. A symbol may have one.
+        let flat = oneSpaced(code)
+        for pattern in [#"(\.font\(\.(?:body|callout|caption2?|headline|subheadline|footnote|largeTitle|title[23]?)\))"#,
+                        #"(\bText\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\) ?\.font\(\.system\(size:)"#] where !captures(pattern, in: flat).isEmpty {
+            failures.append("\(name) draws a text in the system's font: OWFont has a helper for each kind of text")
+        }
+        // What may be monospaced without being a value: a list the user types, and lines to copy.
+        if !["Theme.swift", "VocabularyWindow.swift", "ConfigManager.swift"].contains(name), code.contains("onospaced") {
+            failures.append("\(name) sets a monospaced face: a value takes OWFont.value(), which decides for all of them")
+        }
+    }
+    // SwiftUI says nothing about a font that isn't there, so the picture modes must.
+    for name in ["SnapshotHome.swift", "OverlaySnapshotMode.swift"]
+    where !oneSpaced(sources.first { $0.name == name }?.code ?? "").contains("registerBundledFonts() if let missing = OWFont.missingNote {") {
+        failures.append("\(name) must end with an error when a font is missing (OWFont.missingNote), right after it has registered them")
+    }
+    // Through 2.3.0 the text font was Outfit.
+    let others = [("app/build-dmg.sh", dmg), ("THIRD_PARTY_NOTICES.md", notices)] + sources.map { ("\($0.name)", $0.code) }
+    for (name, text) in others where text.contains("Outfit") { failures.append("\(name) still names Outfit, which the app no longer has") }
+    for name in licences + files where name.hasPrefix("Outfit") { failures.append("app/Resources still holds \(name)") }
+    return failures
+}
diff --git a/app/Tests/HookTests/BundledLicencesChecks.swift b/app/Tests/HookTests/BundledLicencesChecks.swift
index 6d10147..1db8793 100644
--- a/app/Tests/HookTests/BundledLicencesChecks.swift
+++ b/app/Tests/HookTests/BundledLicencesChecks.swift
@@ -9,7 +9,7 @@ func bundledLicencesFailures() -> [String] {
           let dmg = try? String(contentsOf: Hook.repoRoot.appendingPathComponent("app/build-dmg.sh"), encoding: .utf8)
     else { return ["bundled licences: THIRD_PARTY_NOTICES.md or build-dmg.sh unreadable"] }
 
-    let expected = ["Outfit-OFL.txt", "Fraunces-OFL.txt", "jq-COPYING.txt", "WhisperKit-LICENSE.txt",
+    let expected = ["HankenGrotesk-OFL.txt", "Fraunces-OFL.txt", "jq-COPYING.txt", "WhisperKit-LICENSE.txt",
                     "WhisperKit-NOTICES.txt", "swift-argument-parser-LICENSE.txt"]
     for name in expected {
         let text = (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? ""
diff --git a/q2b/app/Tests/HookTests/ValueWidthChecks.swift b/app/Tests/HookTests/ValueWidthChecks.swift
new file mode 100644
index 0000000..09dba4a
--- /dev/null
+++ b/app/Tests/HookTests/ValueWidthChecks.swift
@@ -0,0 +1,68 @@
+import AppKit
+import OpenWhispererKit
+
+/// A value that is too long for its list ends in "…", and no picture mode reports it: the pictures show what
+/// one staged copy has chosen, and most of the longest values are not among them. So all of them are
+/// measured here, in the face they are drawn in, against the room there is.
+func valueWidthFailures() -> [String] {
+    var failures: [String] = []
+    let app = Hook.repoRoot.appendingPathComponent("app")
+    let sources = swiftFiles(in: app.appendingPathComponent("Sources/OpenWhisperer"))
+    func code(_ name: String) -> String { oneSpaced(sources.first { $0.name == name }?.code ?? "") }
+    // The app's own measures, read where they stand, so that another width or size there is seen here.
+    func number(after words: String, in name: String) -> CGFloat {
+        let found = captures(NSRegularExpression.escapedPattern(for: words) + "([0-9.]+)", in: code(name))
+        guard found.count == 1, let value = Double(found[0][0]) else {
+            failures.append("\(name) must say \"\(words)…\" once: the room for a value is worked out from it")
+            return 0
+        }
+        return CGFloat(value)
+    }
+    func hold(_ texts: [String], _ font: NSFont, in room: CGFloat, _ place: String) {
+        for text in texts {
+            let width = (text as NSString).size(withAttributes: [.font: font]).width
+            if width > room {
+                failures.append("\(place): \"\(text)\" is \(String(format: "%.1f", width)) pt wide and has \(String(format: "%.1f", room)), so it would be cut")
+            }
+        }
+    }
+
+    let size = (number(after: "static func value(_ size: CGFloat = ", in: "Theme.swift")
+        * number(after: "static let scale: CGFloat = ", in: "Theme.swift")).rounded()
+    let mono = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
+    /// In a closed list, beside the value: 7 pt at both ends, two gaps of 4, and the arrows.
+    let around: CGFloat = 29.5
+
+    // The five lists of one width, all in Settings → Dictation.
+    let hotkeys = code("HotkeyManager.swift").components(separatedBy: "enum PTTKey").last?.components(separatedBy: "var familyFlag").first ?? ""
+    let keys = captures(#"case \.\w+: return "([^"]+)""#, in: hotkeys).map { $0[0] }
+    let styles = captures(#"\(id: (?:"off"|OverlayStyle\.\w+\.rawValue), label: "([^"]+)"\)"#, in: code("DictationTab.swift")).map { $0[0] }
+    if keys.count < 7 || styles.count < 5 { failures.append("only \(keys.count) trigger keys and \(styles.count) overlay styles found: their widths are not checked") }
+    hold(keys + styles + ["20s"] + OverlayFace.allCases.map(\.label) + (0...OverlayText.maxPinned).map { OverlayText.pinnedOption($0) },
+         mono, in: number(after: "static let width: CGFloat = ", in: "SettingsControls.swift") - around, "a short list in Settings → Dictation")
+
+    // The lists that take the rest of their row, where a row is narrowest: in a theme of lines, 440 less 52
+    // and 24. The label takes 74 and a gap of 8.
+    let row: CGFloat = 364 - 74 - 8 - around
+    let texts = code("SettingsData.swift")
+    let noPersona = captures(#"return "(Automatic \([^"\\]+\))""#, in: texts).map { $0[0] }
+    let named = captures(#"\("[^"]+", "([^"]+)"\)"#, in: texts).map { $0[0] }
+    if noPersona.isEmpty || named.count < 20 { failures.append("SettingsData's labels were not found: their widths are not checked") }
+    hold(noPersona + named + (VoicePersona.automaticPersonas + VoicePersona.overrideOnlyPersonas).map { "Automatic (\($0.name))" }
+         + STTLanguages.all.map(\.name) + OWTheme.allCases.map(\.label), mono, in: row, "a list in Settings")
+    // The play button and its gap stand beside the voice.
+    hold(TTSVoiceRegistry.groups.flatMap { group in group.voices.map { "\(group.name) · \($0.name) (\($0.gender))" } },
+         mono, in: row - 28, "the list of voices")
+    hold(["1.15×"], mono, in: 40, "the volume's number")
+
+    // The word on the overlay's badge, beside its sign, with 4 pt before it and 6 behind.
+    let file = app.appendingPathComponent("Resources/HankenGrotesk-wght.ttf")
+    let faces = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor] ?? []
+    guard let regular = faces.first(where: { CTFontDescriptorCopyAttribute($0, kCTFontStyleNameAttribute) as? String == "Regular" }) else {
+        return failures + ["Hanken Grotesk's regular weight was not found: the overlay's words are not checked"]
+    }
+    hold(OverlayBadge.allCases.map(\.word), CTFontCreateWithFontDescriptor(regular, 11, nil) as NSFont,
+         in: number(after: "static let badgeSlotWide: CGFloat = ", in: "TranscriptionOverlay.swift")
+            - number(after: "static let badgeSize: CGFloat = ", in: "TranscriptionOverlay.swift") - 10, "the overlay's badge")
+    return failures
+}
diff --git a/app/Tests/HookTests/main.swift b/app/Tests/HookTests/main.swift
index 8a39462..d3dc6d3 100644
--- a/app/Tests/HookTests/main.swift
+++ b/app/Tests/HookTests/main.swift
@@ -50,6 +50,8 @@ failures += defaultModeFailures()
 failures += overlayInfoTipFailures()
 failures += jqBundleFailures()
 failures += bundledLicencesFailures()
+failures += bundledFontFailures()
+failures += valueWidthFailures()
 failures += appWordsFailures()
 
 if failures.isEmpty {
diff --git a/app/build-dmg.sh b/app/build-dmg.sh
index a5cab20..fef5679 100755
--- a/app/build-dmg.sh
+++ b/app/build-dmg.sh
@@ -58,7 +58,7 @@ done
 # Copy Info.plist, icon, and fonts
 cp "$SCRIPT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/"
 cp "$SCRIPT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/"
-cp "$SCRIPT_DIR/Resources/Outfit-VariableFont_wght.ttf" "$APP_BUNDLE/Contents/Resources/"
+cp "$SCRIPT_DIR/Resources/HankenGrotesk-wght.ttf" "$APP_BUNDLE/Contents/Resources/"
 cp "$SCRIPT_DIR/Resources/Fraunces.ttf" "$APP_BUNDLE/Contents/Resources/"
 # The licence texts THIRD_PARTY_NOTICES.md points to.
 cp -R "$SCRIPT_DIR/Resources/licenses" "$APP_BUNDLE/Contents/Resources/"
~~~~

## Phase 3. The Agents symbol

**Files:** `SettingsTab.swift`, `AgentsTab.swift`, `AppWindowChecks.swift`.

- **3.1** `take 3 | git apply -`, then the gate.
- **3.2** `lightglass` and `dark`: in `…-settings-agents.png` the tab and the first header show >|, as heavy as
  the microphone and the loudspeaker beside it.
- **3.3** `feat(ui): >| as the symbol of the agents`
- **3.4** The reference. Draw `lightglass`, `darkglass`, `cream`, `dark`, `pastel` into `$R/3-<theme>` and again into
  `$R/3b-<theme>`; `same "$R/3-<theme>" "$R/3b-<theme>"` names the pictures that never come out the same twice
  (those with a spinner). Only they may differ later.

**Differed:** 3.4 names no picture: all 198 pictures of the five themes came out the same twice, so in phase 4 none may differ.

~~~~diff phase-3
diff --git a/app/Sources/OpenWhisperer/Settings/AgentsTab.swift b/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
index 1e370a3..e5cf727 100644
--- a/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
@@ -18,7 +18,7 @@ struct AgentsTab: View {
         VStack(alignment: .leading, spacing: 12) {
             OWCard {
                 VStack(alignment: .leading, spacing: 10) {
-                    OWCardHeader(title: "Coding agents", icon: "wand.and.stars",
+                    OWCardHeader(title: "Coding agents", icon: "chevron.right.to.line",
                                  help: "Connect an agent so its replies are spoken aloud. Connecting adds a hook and a speak tool to that agent's own settings, and Disconnect removes them. Only each agent's standard folder is used. An agent that runs with another settings folder, such as one set in CLAUDE_CONFIG_DIR or CODEX_HOME, gets no voice until the same lines are added there by hand: the question mark next to its name shows them.")
 
                     ForEach(Array(Platform.allCases.enumerated()), id: \.element) { index, platform in
diff --git a/app/Sources/OpenWhisperer/Settings/SettingsTab.swift b/app/Sources/OpenWhisperer/Settings/SettingsTab.swift
index aec1222..fb94f45 100644
--- a/app/Sources/OpenWhisperer/Settings/SettingsTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/SettingsTab.swift
@@ -32,7 +32,7 @@ enum SettingsTab: String, CaseIterable, Identifiable {
         case .general:   return "gearshape"
         case .dictation: return "mic"
         case .voice:     return "speaker.wave.2"
-        case .agents:    return "wand.and.stars"
+        case .agents:    return "chevron.right.to.line"
         case .advanced:  return "wrench.and.screwdriver"
         }
     }
diff --git a/app/Tests/HookTests/AppWindowChecks.swift b/app/Tests/HookTests/AppWindowChecks.swift
index 690907b..c3e8446 100644
--- a/app/Tests/HookTests/AppWindowChecks.swift
+++ b/app/Tests/HookTests/AppWindowChecks.swift
@@ -102,11 +102,20 @@ private func windowGlassFailures(in code: [String: String], count: (String, Stri
         if count(#"\.buttonStyle\(\.link\)"#, text) > count(#"\.foregroundColor\(OWColor\.link\)"#, text) {
             failures.append("\(name) has a link without .foregroundColor(OWColor.link) — it looks like plain text")
         }
+        // The owner, 30 Dec 2026: "change the existing 'Agents' symbol to a >|, but in the same style as now".
+        if text.contains("wand.and.stars") {
+            failures.append("\(name) draws wand.and.stars: the symbol of the agents is chevron.right.to.line")
+        }
         if count(#"\bNSAlert\s*\("#, text) > count(#"\bThemeManager\.styleAlert\("#, text) {
             failures.append("\(name) shows an alert without ThemeManager.styleAlert(_:) — it opens white over a dark theme")
         }
     }
 
+    for name in ["Settings/SettingsTab.swift", "Settings/AgentsTab.swift"]
+    where count(#""chevron\.right\.to\.line""#, code[name] ?? "") != 1 {
+        failures.append("\(name) must draw the symbol of the agents, chevron.right.to.line, once: the tab and its first header show the same")
+    }
+
     // With Reduce Transparency a glass theme's windows are solid, and its details stay its own:
     // through the first cut of 2.2.1 "Check now" turned the system's blue there.
     let tokens = code["Theme.swift"] ?? ""
~~~~

## Phase 4. Lines: the shared pieces and the tab bar

**Files:** `OWLines.swift` (new), `ThemeManager.swift`, `OWBackdrop.swift`, `Theme.swift`, `SettingsControls.swift`, `OWTabBar.swift`,
`SettingsView.swift`, the roots of the five tabs and of setup's last pane, setup's header, `LinesStructureChecks.swift` (new),
`AppWindowChecks.swift`.

- **4.1** `take 4 | git apply -`, then the gate.
- **4.2** The five old themes into `$R/4-<theme>`: `same "$R/3-<theme>" "$R/4-<theme>"` names only the pictures
  of 3.4. **Any other is a fault,** to be found before going on.
- **4.3** `bash "$R/draw.sh" windows autopaper "$R/4-autopaper"`, 66 pictures. Look at Voice and Advanced, light and dark:
  - titlebar and tabs on one strip, no band and no line between them;
  - one line under the tabs, not two; the selected tab's line lies over it, whole, 2 pt high;
  - a line across the window between two groups, none under the last, no card and no shadow;
  - header symbols in the margin; titles, labels, checkboxes and lists on one edge, 52 pt in;
  - lists, fields and buttons 26 pt high; every small button the same grey, only its words in gold or orange;
  - the port's field with a darker edge than a list.

  Marks in the tabs' own rows are still inside the text here: that is phase 5.
- **4.4** `feat(ui): windows drawn with lines in Auto Paper, Paper and Ink`

**Differed:** 4.3, two numbers. "Delete downloaded models…" is 26.5 pt high, not 26: its symbol is half a point higher than the
line of text, in a theme of cards too. And as Advanced opens, the port's field has no darker edge than a list, because it is disabled
while the server runs; `…-settings-advanced-problems.png` shows it enabled, with the darker edge.

~~~~diff phase-4
diff --git a/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift b/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift
index 753d40d..7885f3d 100644
--- a/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift
+++ b/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift
@@ -235,7 +235,7 @@ struct FirstRunAgentPane: View {
     @State private var lastResult: (platform: Platform, ok: Bool, message: String)?
 
     var body: some View {
-        VStack(alignment: .leading, spacing: 10) {
+        OWSections(gap: 10) {
             OWCard {
                 VStack(alignment: .leading, spacing: 10) {
                     ForEach(Array(ordered.enumerated()), id: \.element) { index, platform in
diff --git a/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift b/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift
index 44c219e..bfa81c4 100644
--- a/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift
+++ b/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift
@@ -34,7 +34,7 @@ struct FirstRunView: View {
 
     var body: some View {
         VStack(alignment: .leading, spacing: 0) {
-            header.owPlate()
+            header.owTopStrip()
             Divider().overlay(OWColor.line)
 
             if scrolls {
diff --git a/app/Sources/OpenWhisperer/OWBackdrop.swift b/app/Sources/OpenWhisperer/OWBackdrop.swift
index 0f13de5..010f175 100644
--- a/app/Sources/OpenWhisperer/OWBackdrop.swift
+++ b/app/Sources/OpenWhisperer/OWBackdrop.swift
@@ -15,6 +15,8 @@ extension View {
         background {
             if ThemeManager.surfaces.isGlass {
                 OWCardFace().padding(inset)
+            } else if ThemeManager.drawsLines {
+                OWCardFace().offset(y: 1)   // the line under the titlebar's strip
             }
         }
     }
@@ -25,6 +27,12 @@ extension View {
     func owPlate() -> some View {
         background(OWColor.plate, ignoresSafeAreaEdges: [])
     }
+
+    /// The strip right under the titlebar, the tabs and setup's steps. In a theme of lines it goes on
+    /// from the titlebar in one colour; elsewhere it is a plate like the others.
+    func owTopStrip() -> some View {
+        background(ThemeManager.drawsLines ? OWColor.pillFill : OWColor.plate, ignoresSafeAreaEdges: [])
+    }
 }
 
 /// What a card is drawn with, in every window.
@@ -32,8 +40,21 @@ extension View {
 /// In a glass theme its line is champagne, and lit from above: full at the top, softer at the
 /// bottom, as light runs along the rim of a glass. It is what tells a white card from a white
 /// desktop. No shadow under a see-through fill: it would show through and grey the card.
+///
+/// In a theme of lines a card is a section of the page: no fill, no edge, and one line across the window
+/// above it. The line stands one point higher than the section, so that the first one falls on the line
+/// under the tabs and is not a second line beside it. There is none under the last section.
 struct OWCardFace: View {
     var body: some View {
+        if ThemeManager.drawsLines {
+            OWColor.line.frame(height: 1).frame(maxHeight: .infinity, alignment: .top).offset(y: -1)
+        } else {
+            card
+        }
+    }
+
+    @ViewBuilder
+    private var card: some View {
         let glass = ThemeManager.isGlassTheme
         let shape = RoundedRectangle(cornerRadius: glass ? 14 : 12, style: .continuous)
         shape
@@ -167,9 +188,12 @@ private final class OWBackdropFills: NSView {
         let palettes = ThemeManager.activePalettes
         ground.color = .ow(palettes.light.page, palettes.dark.page,
                            opacity: (surfaces.light.wash, surfaces.dark.wash))
-        titlePlate.color = .ow(palettes.light.page, palettes.dark.page,
+        // In a theme of lines the title stands on the strip that goes on under the tabs (`owTopStrip`).
+        let lines = ThemeManager.drawsLines
+        let strip: KeyPath<OWPalette, UInt32> = lines ? \.pillFill : \.page
+        titlePlate.color = .ow(palettes.light[keyPath: strip], palettes.dark[keyPath: strip],
                                opacity: (surfaces.light.plate, surfaces.dark.plate))
-        titlePlate.isHidden = !surfaces.isGlass
+        titlePlate.isHidden = !surfaces.isGlass && !lines
         needsLayout = true
     }
 
diff --git a/q4/app/Sources/OpenWhisperer/OWLines.swift b/app/Sources/OpenWhisperer/OWLines.swift
new file mode 100644
index 0000000..e8228f2
--- /dev/null
+++ b/app/Sources/OpenWhisperer/OWLines.swift
@@ -0,0 +1,75 @@
+import OpenWhispererKit
+import SwiftUI
+
+// The measures of a theme of lines (`OWTheme.structure`), and the modifiers that put a thing in its
+// place there and leave it alone in every other theme.
+//
+// Each hands SwiftUI another number, never another view. So what stands inside keeps its state when the
+// theme is changed, and a theme of cards is drawn by the same code as before.
+
+enum OWLines {
+    /// From the window's edge to where every text begins, and from its end to the other edge.
+    static let textEdge: CGFloat = 52
+    static let trailing: CGFloat = 24
+    /// Around a section: from the line above it to its first row, and from its last to the next line.
+    static let section = EdgeInsets(top: 20, leading: textEdge, bottom: 23, trailing: trailing)
+    /// From the middle of a mark to the text it belongs to.
+    static let markToText: CGFloat = 21
+    /// A list, a field, a button.
+    static let corner: CGFloat = 5
+}
+
+/// The groups of a window, one under the other: cards with a gap between them, or sections that touch,
+/// each with its line.
+struct OWSections<Content: View>: View {
+    var gap: CGFloat = 12
+    @ViewBuilder let content: Content
+
+    var body: some View {
+        VStack(alignment: .leading, spacing: ThemeManager.drawsLines ? 0 : gap) { content }
+    }
+}
+
+extension View {
+    /// A mark beside a text: a tick, a state's dot, a symbol, a spinner. In a theme of lines it hangs in
+    /// the margin and takes no room, so that its text begins where every other does. `width` is the place
+    /// it takes in a theme of cards. `spacing` is that of its row, which takes `owMarkedRow` with the
+    /// same number: without it the text stands that far to the right.
+    func owMark(width: CGFloat? = nil, spacing: CGFloat) -> some View {
+        let lines = ThemeManager.drawsLines
+        return fixedSize()
+            .frame(width: lines ? 0 : width)
+            .offset(x: lines ? spacing - OWLines.markToText : 0)
+    }
+
+    /// The row of such a mark, put on the stack itself.
+    func owMarkedRow(spacing: CGFloat) -> some View {
+        padding(.leading, ThemeManager.drawsLines ? -spacing : 0)
+    }
+
+    /// Rows that stand under another one: moved in on a card, on the one edge in a theme of lines.
+    func owIndent(_ width: CGFloat) -> some View {
+        padding(.leading, ThemeManager.drawsLines ? 0 : width)
+    }
+
+    /// The strips above and below first-run setup's panes.
+    func owChrome(vertical: CGFloat) -> some View {
+        let lines = ThemeManager.drawsLines
+        return padding(.leading, lines ? OWLines.textEdge : 16)
+            .padding(.trailing, lines ? OWLines.trailing : 16)
+            .padding(.vertical, vertical)
+    }
+
+    /// The box of a text field. On the flat page its edge is as dark as an empty checkbox's: an empty field has
+    /// nothing else that says what it is, where a list has its words and arrows.
+    func owFieldFace(isError: Bool = false) -> some View {
+        let lines = ThemeManager.drawsLines
+        let shape = RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6)
+        let edge = lines ? OWColor.checkboxBorder : OWColor.pickerBorder
+        return padding(.horizontal, 7)
+            .padding(.vertical, 5)
+            .background(shape.fill(OWColor.pickerBg))
+            .overlay(shape.inset(by: lines ? 0.5 : 0)
+                .stroke(isError ? OWColor.danger : edge, lineWidth: 1))
+    }
+}
diff --git a/app/Sources/OpenWhisperer/Settings/AdvancedTab.swift b/app/Sources/OpenWhisperer/Settings/AdvancedTab.swift
index a5077a6..b17b1dd 100644
--- a/app/Sources/OpenWhisperer/Settings/AdvancedTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/AdvancedTab.swift
@@ -20,7 +20,7 @@ struct AdvancedTab: View {
     @State private var oldVoiceFilesRemovedBanner = false
 
     var body: some View {
-        VStack(alignment: .leading, spacing: 12) {
+        OWSections {
             OWCard {
                 VStack(alignment: .leading, spacing: 8) {
                     OWCardHeader(title: "Models", icon: "cpu",
diff --git a/app/Sources/OpenWhisperer/Settings/AgentsTab.swift b/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
index e5cf727..e47b014 100644
--- a/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
@@ -15,7 +15,7 @@ struct AgentsTab: View {
     @State private var selectedPersona = VoicePersona.automatic
 
     var body: some View {
-        VStack(alignment: .leading, spacing: 12) {
+        OWSections {
             OWCard {
                 VStack(alignment: .leading, spacing: 10) {
                     OWCardHeader(title: "Coding agents", icon: "chevron.right.to.line",
diff --git a/app/Sources/OpenWhisperer/Settings/DictationTab.swift b/app/Sources/OpenWhisperer/Settings/DictationTab.swift
index aa0e437..8560e42 100644
--- a/app/Sources/OpenWhisperer/Settings/DictationTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/DictationTab.swift
@@ -27,7 +27,7 @@ struct DictationTab: View {
     @State private var saveDebounce: DispatchWorkItem?
 
     var body: some View {
-        VStack(alignment: .leading, spacing: 12) {
+        OWSections {
             howYouTalkCard
             languageCard
             appFocusCard
diff --git a/app/Sources/OpenWhisperer/Settings/GeneralTab.swift b/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
index b1d5c87..77d3437 100644
--- a/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
@@ -19,7 +19,7 @@ struct GeneralTab: View {
     @State private var diagnosticsCopied = false
 
     var body: some View {
-        VStack(alignment: .leading, spacing: 12) {
+        OWSections {
             modelLoadingBanner
             serverProblemBanner
             voiceProblemBanner
diff --git a/app/Sources/OpenWhisperer/Settings/OWTabBar.swift b/app/Sources/OpenWhisperer/Settings/OWTabBar.swift
index 60dbf51..855b83a 100644
--- a/app/Sources/OpenWhisperer/Settings/OWTabBar.swift
+++ b/app/Sources/OpenWhisperer/Settings/OWTabBar.swift
@@ -40,12 +40,13 @@ struct OWTabBar: View {
         .padding(.horizontal, 8)
         .padding(.top, 8)
         .padding(.bottom, 6)
-        .owPlate()
-        // Hairline seam so the bar reads as chrome. (The system focus ring is
-        // suppressed below — it drew as a blue band across the bar.)
-        .overlay(alignment: .bottom) {
+        // Hairline seam so the bar reads as chrome, behind the tabs: in a theme of lines the selected
+        // one draws over it. (The system focus ring is suppressed below: it drew as a blue band
+        // across the bar.)
+        .background(alignment: .bottom) {
             Rectangle().fill(OWColor.line).frame(height: 1)
         }
+        .owTopStrip()
         .focusable()
         .focusEffectDisabled()
         .onMoveCommand { direction in
@@ -75,6 +76,10 @@ private struct OWTabButton: View {
     private static let labelHeight: CGFloat = 35
 
     var body: some View {
+        let lines = ThemeManager.drawsLines
+        let text = lines ? (isSelected || isHovered ? OWColor.ink : OWColor.inkSoft)
+            : (isSelected ? OWColor.onAccent : OWColor.inkSoft)
+        let pill: Color = lines ? .clear : (isSelected ? OWColor.accent : (isHovered ? OWColor.pillFill : .clear))
         Button(action: action) {
             VStack(spacing: 3) {
                 if tab.usesAppLogo, let icon = NSApp.applicationIconImage {
@@ -84,26 +89,31 @@ private struct OWTabButton: View {
                                 Circle()
                                     .fill(OWColor.warn)
                                     .frame(width: 8, height: 8)
-                                    .overlay(Circle().stroke(OWColor.page, lineWidth: 1.5))
+                                    .overlay(Circle().stroke(lines ? OWColor.pillFill : OWColor.page, lineWidth: 1.5))
                                     .offset(x: 3, y: -2)
                             }
                         }
                 } else {
                     Image(systemName: tab.icon)
                         .font(.system(size: 15, weight: .regular))
+                        .frame(height: lines ? 17 : nil)   // one height, so that the words are level
                     Text(tab.title)
                         .font(OWFont.body(11))
                 }
             }
             .frame(height: Self.labelHeight)
-            .foregroundColor(isSelected ? OWColor.onAccent : OWColor.inkSoft)
+            .foregroundColor(text)
             .frame(maxWidth: .infinity)
             .padding(.vertical, 7)
-            .background(
-                RoundedRectangle(cornerRadius: 7)
-                    .fill(isSelected ? OWColor.accent
-                                     : (isHovered ? OWColor.pillFill : Color.clear))
-            )
+            .background(RoundedRectangle(cornerRadius: 7).fill(pill))
+            // Down to the edge of the strip, over its line: the strip is padded 6 pt below the tabs.
+            .overlay(alignment: .bottom) {
+                Rectangle()
+                    .fill(lines && isSelected ? OWColor.accentDeep : .clear)
+                    .frame(height: 2)
+                    .padding(.horizontal, 12)
+                    .offset(y: 6)
+            }
             .contentShape(Rectangle())
         }
         .buttonStyle(.plain)
diff --git a/app/Sources/OpenWhisperer/Settings/SettingsView.swift b/app/Sources/OpenWhisperer/Settings/SettingsView.swift
index fec5adf..aab5ccc 100644
--- a/app/Sources/OpenWhisperer/Settings/SettingsView.swift
+++ b/app/Sources/OpenWhisperer/Settings/SettingsView.swift
@@ -22,6 +22,7 @@ struct SettingsView: View {
     var body: some View {
         VStack(spacing: 0) {
             OWTabBar(selection: $selection.tab, needsAttention: needsAttention)
+                .zIndex(1)   // in a theme of lines the first section's line falls on the bar's own
 
             if scrolls {
                 ScrollView { tab }
@@ -43,7 +44,8 @@ struct SettingsView: View {
             case .advanced:  AdvancedTab()
             }
         }
-        .padding(18)
+        // A theme of lines draws from edge to edge: its sections bring their own margins.
+        .padding(ThemeManager.drawsLines ? 0 : 18)
         .frame(width: Self.contentWidth, alignment: .topLeading)
     }
 
diff --git a/app/Sources/OpenWhisperer/Settings/VoiceTab.swift b/app/Sources/OpenWhisperer/Settings/VoiceTab.swift
index 694539a..eda9f15 100644
--- a/app/Sources/OpenWhisperer/Settings/VoiceTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/VoiceTab.swift
@@ -17,7 +17,7 @@ struct VoiceTab: View {
     @State private var voiceSections: [OWPickerSection] = []
 
     var body: some View {
-        VStack(alignment: .leading, spacing: 12) {
+        OWSections {
             OWCard {
                 VStack(alignment: .leading, spacing: 10) {
                     OWCardHeader(title: "Sound", icon: "speaker.wave.2.fill",
@@ -101,7 +101,7 @@ struct VoiceTab: View {
                             .help("How loud replies are read aloud. 1× is normal; higher may clip.")
                             Text(SettingsData.multiplierLabel(selectedVolume))
                                 .font(OWFont.value())
-                                .foregroundColor(OWColor.inkSoft)
+                                .foregroundColor(OWColor.value)
                                 .frame(width: 40, alignment: .trailing)
                         }
                         .frame(maxWidth: .infinity)
diff --git a/app/Sources/OpenWhisperer/SettingsControls.swift b/app/Sources/OpenWhisperer/SettingsControls.swift
index 3ccaaf6..150779b 100644
--- a/app/Sources/OpenWhisperer/SettingsControls.swift
+++ b/app/Sources/OpenWhisperer/SettingsControls.swift
@@ -20,8 +20,8 @@ struct OWCard<Content: View>: View {
         content
             // Every card as wide as the tab, whatever it holds.
             .frame(maxWidth: .infinity, alignment: .leading)
-            .padding(.horizontal, 14)
-            .padding(.vertical, 12)
+            .padding(ThemeManager.drawsLines ? OWLines.section
+                                             : EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
             .background(OWCardFace())
     }
 }
@@ -42,6 +42,24 @@ struct OWAppLogo: View {
     }
 }
 
+// MARK: - OWSign
+
+/// The symbol of a card's header, or of a row that names a part of the app.
+struct OWSign: View {
+    let symbol: String
+    /// On the flat page a row's symbol is as grey as the row's text, so that it weighs less than a title's.
+    var inRow = false
+
+    var body: some View {
+        let lines = ThemeManager.drawsLines
+        Image(systemName: symbol)
+            // accentDeep at full opacity: bright accent at 0.75 on white is ~1.9:1. In a theme of lines
+            // it stands alone in the margin: the size of the text beside it, and the ink of a title.
+            .font(.system(size: lines ? 13 : 10, weight: lines ? .regular : .semibold))
+            .foregroundColor(!lines ? OWColor.accentDeep : (inRow ? OWColor.inkSoft : OWColor.ink))
+    }
+}
+
 // MARK: - OWCardHeader
 
 struct OWCardHeader: View {
@@ -51,13 +69,12 @@ struct OWCardHeader: View {
 
     var body: some View {
         HStack(spacing: 6) {
-            RoundedRectangle(cornerRadius: 1)
-                .fill(OWColor.accent)
-                .frame(width: 2, height: 13)
-            Image(systemName: icon)
-                // accentDeep at full opacity: bright accent at 0.75 on white is ~1.9:1.
-                .font(.system(size: 10, weight: .semibold))
-                .foregroundColor(OWColor.accentDeep)
+            if !ThemeManager.drawsLines {
+                RoundedRectangle(cornerRadius: 1)
+                    .fill(OWColor.accent)
+                    .frame(width: 2, height: 13)
+            }
+            OWSign(symbol: icon).owMark(spacing: 6)
             // The brand serif, at the top of the type scale, in full ink — headers were
             // 11pt inkSoft, i.e. lighter than the content beneath them.
             Text(title)
@@ -67,6 +84,7 @@ struct OWCardHeader: View {
                 OWInfoTip(text: help, subject: title)
             }
         }
+        .owMarkedRow(spacing: 6)
     }
 }
 
@@ -87,7 +105,7 @@ struct OWInfoTip: View {
         Button { show = true } label: {
             Image(systemName: "info.circle")
                 .font(.system(size: 11))
-                .foregroundColor(OWColor.accentDeep)
+                .foregroundColor(ThemeManager.drawsLines ? OWColor.inkFaint : OWColor.accentDeep)
                 .contentShape(Rectangle())
         }
             .buttonStyle(.plain)
@@ -136,7 +154,7 @@ struct OWInternalDivider: View {
     var body: some View {
         Rectangle()
             .fill(OWColor.line)
-            .frame(height: 0.5)
+            .frame(height: ThemeManager.drawsLines ? 1 : 0.5)
     }
 }
 
@@ -369,7 +387,7 @@ struct OWSearchablePicker: View {
                 Image(systemName: "checkmark")
                     .font(.system(size: 9, weight: .bold))
                     .frame(width: 12)
-                    .foregroundColor(OWColor.accent)
+                    .foregroundColor(OWColor.listTick)
                     .opacity(option.id == selection ? 1 : 0)
                 Text(isSearching ? option.resolvedSearchLabel : option.label)
                     .font(OWFont.body(11))
@@ -494,7 +512,7 @@ struct OWAppPicker: View {
                 Image(systemName: "checkmark")
                     .font(.system(size: 9, weight: .bold))
                     .frame(width: 12)
-                    .foregroundColor(OWColor.accent)
+                    .foregroundColor(OWColor.listTick)
                     .opacity(id == selection ? 1 : 0)
                 Text(label)
                     .font(OWFont.body(11))
@@ -516,24 +534,21 @@ struct OWAppPicker: View {
 struct OWCheckbox: View {
     let label: String
     @Binding var isOn: Bool
-    var tint: Color = OWColor.accent
 
     var body: some View {
         Button {
             isOn.toggle()
         } label: {
-            HStack(spacing: 5) {
+            let lines = ThemeManager.drawsLines
+            let shape = RoundedRectangle(cornerRadius: lines ? 3 : 4, style: .continuous)
+            HStack(spacing: lines ? 8 : 5) {
                 ZStack {
-                    RoundedRectangle(cornerRadius: 4, style: .continuous)
-                        .fill(isOn ? tint : Color.clear)
-                        .overlay(
-                            RoundedRectangle(cornerRadius: 4, style: .continuous)
-                                .strokeBorder(
-                                    isOn ? tint : OWColor.checkboxBorder,
-                                    lineWidth: 1
-                                )
-                        )
-                        .frame(width: 13, height: 13)
+                    shape
+                        .fill(isOn ? OWColor.accent : Color.clear)
+                        .overlay(shape.strokeBorder(
+                            isOn ? (lines ? OWColor.accentDeep : OWColor.accent) : OWColor.checkboxBorder,
+                            lineWidth: 1))
+                        .frame(width: lines ? 14 : 13, height: lines ? 14 : 13)
                     if isOn {
                         Image(systemName: "checkmark")
                             .font(.system(size: 8, weight: .bold))
@@ -582,15 +597,17 @@ struct ModernStatusRow: View {
     let status: VoiceServerStatus
 
     var body: some View {
+        let lines = ThemeManager.drawsLines
         HStack(spacing: 8) {
             ZStack {
                 Circle()
-                    .fill(dotColor.opacity(0.18))
+                    .fill(dotColor.opacity(lines ? 0 : 0.18))
                     .frame(width: 18, height: 18)
                 Circle()
                     .fill(dotColor)
                     .frame(width: 7, height: 7)
             }
+            .owMark(spacing: 8)
 
             VStack(alignment: .leading, spacing: 1) {
                 Text(label)
@@ -607,14 +624,15 @@ struct ModernStatusRow: View {
 
             Text(":\(port)")
                 .font(OWFont.value())
-                .foregroundColor(OWColor.inkSoft)
-                .padding(.horizontal, 5)
+                .foregroundColor(OWColor.value)
+                .padding(.horizontal, lines ? 0 : 5)
                 .padding(.vertical, 2)
                 .background(
                     RoundedRectangle(cornerRadius: 4, style: .continuous)
-                        .fill(OWColor.pillFill)
+                        .fill(lines ? Color.clear : OWColor.pillFill)
                 )
         }
+        .owMarkedRow(spacing: 8)
         .padding(.vertical, 4)
         // On screen only the dot's colour says it.
         .accessibilityElement(children: .combine)
@@ -644,7 +662,7 @@ struct OWSlider: View {
     var onCommit: (() -> Void)? = nil
 
     private static let knob: CGFloat = 13
-    private static let track: CGFloat = 4
+    private var track: CGFloat { ThemeManager.drawsLines ? 2 : 4 }
 
     var body: some View {
         GeometryReader { geo in
@@ -655,10 +673,10 @@ struct OWSlider: View {
             ZStack(alignment: .leading) {
                 Capsule()
                     .fill(OWColor.track)
-                    .frame(height: Self.track)
+                    .frame(height: track)
                 Capsule()
-                    .fill(OWColor.accent)
-                    .frame(width: x + Self.knob / 2, height: Self.track)
+                    .fill(ThemeManager.drawsLines ? OWColor.accentDeep : OWColor.accent)
+                    .frame(width: x + Self.knob / 2, height: track)
                 Circle()
                     .fill(OWColor.surface)
                     .overlay(Circle().stroke(OWColor.accentDeep, lineWidth: 1.5))
@@ -716,13 +734,7 @@ struct OWTextField: View {
             .font(OWFont.value())
             .foregroundColor(OWColor.ink)
             .frame(minHeight: 16)
-            .padding(.horizontal, 7)
-            .padding(.vertical, 5)
-            .background(RoundedRectangle(cornerRadius: 6).fill(OWColor.pickerBg))
-            .overlay(
-                RoundedRectangle(cornerRadius: 6)
-                    .stroke(isError ? OWColor.danger : OWColor.pickerBorder, lineWidth: 1)
-            )
+            .owFieldFace(isError: isError)
     }
 }
 
@@ -736,11 +748,17 @@ struct OWPermissionRow: View {
     @State private var isHovered = false
 
     var body: some View {
+        let lines = ThemeManager.drawsLines
+        // On a card a missing grant fills its row. On the flat page the triangle in the margin and
+        // "Grant" say it, and the row under the pointer is filled a little past its text.
+        let fill: Color = !granted && !lines ? OWColor.warn.opacity(0.10)
+            : (isHovered ? OWColor.pillFill.opacity(lines ? 1 : 0.6) : .clear)
         Button(action: action) {
             HStack(spacing: 6) {
                 Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                     .font(.system(size: 10))
                     .foregroundColor(granted ? OWColor.live : OWColor.warn)
+                    .owMark(spacing: 6)
                 Text(label)
                     .font(OWFont.body(11))
                     .foregroundColor(granted ? OWColor.inkSoft : OWColor.ink)
@@ -754,12 +772,13 @@ struct OWPermissionRow: View {
                     .font(.system(size: 9, weight: .semibold))
                     .foregroundColor(OWColor.inkFaint)
             }
-            .padding(.horizontal, 6)
+            .owMarkedRow(spacing: 6)
+            .padding(.horizontal, lines ? 0 : 6)
             .padding(.vertical, 4)
             .background(
-                RoundedRectangle(cornerRadius: 6)
-                    .fill(!granted ? OWColor.warn.opacity(0.10)
-                                   : (isHovered ? OWColor.pillFill.opacity(0.6) : Color.clear))
+                RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6)
+                    .fill(fill)
+                    .padding(.horizontal, lines ? -6 : 0)
             )
             .contentShape(Rectangle())
         }
@@ -784,11 +803,13 @@ struct OWStatusLine: View {
                 .font(.system(size: 10))
                 .foregroundColor(iconColor)
                 .accessibilityHidden(true)
+                .owMark(spacing: 6)
             Text(line.text)
                 .font(OWFont.body(11))
                 .foregroundColor(line.kind == .problem ? OWColor.ink : OWColor.inkSoft)
                 .fixedSize(horizontal: false, vertical: true)
         }
+        .owMarkedRow(spacing: 6)
     }
 
     private var icon: String {
@@ -817,7 +838,7 @@ struct OWPrimaryButtonStyle: ButtonStyle {
             .padding(.horizontal, 12)
             .padding(.vertical, 6)
             .background(
-                RoundedRectangle(cornerRadius: 7, style: .continuous)
+                RoundedRectangle(cornerRadius: ThemeManager.drawsLines ? OWLines.corner : 7, style: .continuous)
                     .fill(OWColor.accent.opacity(configuration.isPressed ? 0.85 : 1.0))
             )
             .foregroundColor(OWColor.onAccent)
@@ -832,15 +853,18 @@ struct OWRowButtonStyle: ButtonStyle {
 
     func makeBody(configuration: Configuration) -> some View {
         let color: Color = tinted ? OWColor.success : (urgent ? OWColor.warn : OWColor.inkSoft)
+        let lines = ThemeManager.drawsLines
+        let pressed = configuration.isPressed
+        // On the flat page every button is the same grey, and what it is for is said by the colour of its words.
+        let fill = lines ? (pressed ? OWColor.line : OWColor.pillFill)
+            : (tinted || urgent ? color.opacity(pressed ? 0.22 : OWTheme.tintOpacity)
+                                : OWColor.pillFill.opacity(pressed ? 1.0 : 0.7))
         configuration.label
             .font(OWFont.body(11))
-            .padding(.horizontal, 8)
-            .padding(.vertical, 5)
+            .padding(.horizontal, lines ? 9 : 8)
+            .padding(.vertical, lines ? 4.5 : 5)   // 26 pt, as the lists
             .background(
-                RoundedRectangle(cornerRadius: 6, style: .continuous)
-                    .fill(tinted || urgent
-                          ? color.opacity(configuration.isPressed ? 0.22 : OWTheme.tintOpacity)
-                          : OWColor.pillFill.opacity(configuration.isPressed ? 1.0 : 0.7))
+                RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6, style: .continuous).fill(fill)
             )
             .foregroundColor(color)
             .contentShape(RoundedRectangle(cornerRadius: 6))
@@ -868,8 +892,7 @@ struct PortField: View {
                     .font(OWFont.body(11))
                     .frame(minWidth: 60, alignment: .leading)
             }
-            TextField("", text: $text)
-                .textFieldStyle(.roundedBorder)
+            field
                 .font(OWFont.value())
                 .frame(width: 70)
                 .accessibilityLabel("Port")
@@ -888,4 +911,16 @@ struct PortField: View {
                 }
         }
     }
+
+    /// The system's bezel on a card, the app's own field on the flat page. A text field's style can't be
+    /// chosen by a value, so this is a branch: the text is kept above it.
+    @ViewBuilder
+    private var field: some View {
+        if ThemeManager.drawsLines {
+            TextField("", text: $text).textFieldStyle(.plain).frame(minHeight: 16)
+                .owFieldFace(isError: !isValid && !text.isEmpty)
+        } else {
+            TextField("", text: $text).textFieldStyle(.roundedBorder)
+        }
+    }
 }
diff --git a/app/Sources/OpenWhisperer/Theme.swift b/app/Sources/OpenWhisperer/Theme.swift
index 69a1cd0..a73f986 100644
--- a/app/Sources/OpenWhisperer/Theme.swift
+++ b/app/Sources/OpenWhisperer/Theme.swift
@@ -82,7 +82,7 @@ enum OWColor {
     static var success: Color { accentDeep }
     /// A button drawn as a link. The system's blue, but in a glass theme a colour the contrast checks
     /// cover: the gold of its other details, with Reduce Transparency too.
-    static var link: Color { ThemeManager.isGlassTheme ? accentDeep : Color(nsColor: .linkColor) }
+    static var link: Color { ThemeManager.isGlassTheme ? accentDeep : (ThemeManager.drawsLines ? ink : Color(nsColor: .linkColor)) }
     // Fills
     static var pillFill: Color { token(\.pillFill) }
     static var pickerBg: Color { token(\.pickerBg) }
@@ -90,12 +90,17 @@ enum OWColor {
     static var checkboxBorder: Color { token(\.checkboxBorder) }
     // Details of the controls that the glass themes draw in their own way.
     /// The empty part of a slider. On a white card the plain fill is hardly there.
-    static var track: Color { ThemeManager.isGlassTheme ? checkboxBorder.opacity(0.4) : pillFill }
+    static var track: Color { ThemeManager.isGlassTheme ? checkboxBorder.opacity(0.4) : (ThemeManager.drawsLines ? pickerBorder : pillFill) }
     /// The edge of a control that opens a list. Softer than a checkbox's, which has nothing but
     /// its edge: here the words and the arrows say what it is.
-    static var listBorder: Color { ThemeManager.isGlassTheme ? pickerBorder : checkboxBorder }
+    static var listBorder: Color { ThemeManager.isGlassTheme ? pickerBorder : (ThemeManager.drawsLines ? pickerBorder : checkboxBorder) }
     /// The arrows on it: the gold that can be seen on a white card.
-    static var listArrows: Color { ThemeManager.isGlassTheme ? accentDeep : accent.opacity(0.6) }
+    static var listArrows: Color { ThemeManager.isGlassTheme ? accentDeep : (ThemeManager.drawsLines ? inkFaint : accent.opacity(0.6)) }
+    /// The tick beside the chosen row of a list. `accent` is a fill: on Paper's page it is 2.2:1.
+    static var listTick: Color { ThemeManager.drawsLines ? accentDeep : accent }
+    /// A value alone in its place: a port, the volume, a count, a version, an engine's name. On the flat page it
+    /// is ink among grey text; on a card it is as grey as the text around it.
+    static var value: Color { ThemeManager.drawsLines ? ink : inkSoft }
     // Status semantics — warm equivalents of system red/amber/green so dots + badges don't
     // clash with the palette (the system colors are especially jarring in dark mode).
     static var recording: Color { token(\.recording) }
diff --git a/app/Sources/OpenWhisperer/ThemeManager.swift b/app/Sources/OpenWhisperer/ThemeManager.swift
index d99e818..606373a 100644
--- a/app/Sources/OpenWhisperer/ThemeManager.swift
+++ b/app/Sources/OpenWhisperer/ThemeManager.swift
@@ -22,6 +22,8 @@ final class ThemeManager: ObservableObject, Observable {
     /// A glass theme is in force, see-through or not: with Reduce Transparency its windows are
     /// solid, and its lines and controls stay its own.
     static var isGlassTheme: Bool { shared.look.isGlassTheme }
+    /// The windows are one flat page with lines in place of cards (`OWTheme.structure`).
+    static var drawsLines: Bool { shared.look.structure == .lines }
     /// Reduce Transparency is on in macOS. Observed like the others: a view that says so changes
     /// with the switch.
     static var reducesTransparency: Bool { shared.look.reducesTransparency }
@@ -41,6 +43,7 @@ final class ThemeManager: ObservableObject, Observable {
     private struct Look {
         let palettes: (light: OWPalette, dark: OWPalette)
         let surfaces: OWSurfaces
+        let structure: OWTheme.Structure
         let isGlassTheme: Bool
         let reducesTransparency: Bool
     }
@@ -73,6 +76,7 @@ final class ThemeManager: ObservableObject, Observable {
             theme: theme,
             reduceTransparency: reduces,
             increaseContrast: options.accessibilityDisplayShouldIncreaseContrast),
+            structure: theme.structure,
             isGlassTheme: theme.isGlass, reducesTransparency: reduces)
     }
 
@@ -141,8 +145,11 @@ final class ThemeManager: ObservableObject, Observable {
         backdrop?.paint(surfaces)
         window.isOpaque = !glass
         window.backgroundColor = glass ? groundClear : .ow(activePalettes.light.page, activePalettes.dark.page)
-        window.titlebarAppearsTransparent = glass
-        window.titlebarSeparatorStyle = glass ? .none : .automatic
+        // The backdrop draws under the title, or the system does. In a theme of lines that is the strip
+        // the tabs stand on, and the window stays solid: only the two lines above make it see-through.
+        let drawsTitlebar = glass || drawsLines
+        window.titlebarAppearsTransparent = drawsTitlebar
+        window.titlebarSeparatorStyle = drawsTitlebar ? .none : .automatic
         // Set, even to false, this ends the system's own rule for a see-through window, which lets
         // a press on a transparent point through to the app behind.
         if glass { window.ignoresMouseEvents = false }
diff --git a/app/Tests/HookTests/AppWindowChecks.swift b/app/Tests/HookTests/AppWindowChecks.swift
index c3e8446..106d795 100644
--- a/app/Tests/HookTests/AppWindowChecks.swift
+++ b/app/Tests/HookTests/AppWindowChecks.swift
@@ -140,7 +140,7 @@ private func windowGlassFailures(in code: [String: String], count: (String, Stri
     for line in [
         "static var isGlassTheme: Bool { shared.look.isGlassTheme }",
         "let reduces = options.accessibilityDisplayShouldReduceTransparency",
-        "isGlassTheme: theme.isGlass, reducesTransparency: reduces)",
+        "structure: theme.structure,\n            isGlassTheme: theme.isGlass, reducesTransparency: reduces)",
         "registrar.access(self, keyPath: \\.look)",
         "forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main\n        ) { [weak self] _ in self?.apply() }",
     ] where !manager.contains(line) {
@@ -152,9 +152,10 @@ private func windowGlassFailures(in code: [String: String], count: (String, Stri
     }
     let ground = functionBody(named: "paintGround", in: manager) ?? ""
     for line in ["let glass = backdrop != nil && surfaces.isGlass", "window.isOpaque = !glass",
-                 "window.backgroundColor = glass ? groundClear :", "window.titlebarAppearsTransparent = glass"]
+                 "window.backgroundColor = glass ? groundClear :", "let drawsTitlebar = glass || drawsLines\n",
+                 "window.titlebarAppearsTransparent = drawsTitlebar\n"]
     where !ground.contains(line) {
-        failures.append("ThemeManager.paintGround must hold \"\(line)\": a window is see-through only while its backdrop draws glass")
+        failures.append("ThemeManager.paintGround must hold \"\(line)\": a window is see-through only while its backdrop draws glass, and its titlebar is the backdrop's there and in the themes of lines only")
     }
     if count(#"\.isOpaque\s*="#, manager) != 1 || count(#"\.titlebarAppearsTransparent\s*="#, manager) != 1 {
         failures.append("ThemeManager must decide in one place, paintGround, whether a window is see-through")
diff --git a/q4/app/Tests/HookTests/LinesStructureChecks.swift b/app/Tests/HookTests/LinesStructureChecks.swift
new file mode 100644
index 0000000..5207a9a
--- /dev/null
+++ b/app/Tests/HookTests/LinesStructureChecks.swift
@@ -0,0 +1,70 @@
+import Foundation
+
+/// The themes whose windows are one flat page with lines (`OWTheme.structure`). Which they are is in the
+/// Kit's checks. Here: that the app asks in one place, that every window's groups are put together by
+/// the piece that knows both ways, and that a mark hung in the margin has the row that makes up for it.
+/// Without these the pictures of the other themes are right, and those of Paper and Ink are not.
+func linesStructureFailures() -> [String] {
+    var failures: [String] = []
+    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
+    func code(_ name: String) -> String { oneSpaced(sources.first { $0.name == name }?.code ?? "") }
+    func count(_ pattern: String, in text: String) -> Int { captures("(\(pattern))", in: text).count }
+
+    // Observed, or a window that is open keeps its cards when Paper is picked.
+    let manager = code("ThemeManager.swift")
+    for line in ["static var drawsLines: Bool { shared.look.structure == .lines }", "structure: theme.structure,"] where !manager.contains(line) {
+        failures.append("ThemeManager must hold \"\(line)\": the windows' structure is part of the observed look")
+    }
+    for (name, text) in sources where name != "ThemeManager.swift" {
+        if count(#"\.structure\b"#, in: text) > 0 { failures.append("\(name) asks a theme for its structure: ThemeManager.drawsLines is the observed answer") }
+        if count(#"\b[tT]heme\s*[!=]=\s*\."#, in: text) > 0 { failures.append("\(name) asks for one theme by name: what a theme does is said in OWTheme's switches") }
+        // Not `.paper`: the pages behind the pictures have a case of that name.
+        if count(#"\bcase \.(?:autoGlass|lightGlass|darkGlass|autoPaper|ink)\b"#, in: text) > 0 { failures.append("\(name) has a case for one theme: the switches over the themes are OWTheme's") }
+    }
+
+    // The groups of a window.
+    for tab in ["GeneralTab", "DictationTab", "VoiceTab", "AgentsTab", "AdvancedTab"] where !code("\(tab).swift").contains("var body: some View { OWSections {") {
+        failures.append("\(tab)'s cards must stand in OWSections: in Paper and Ink they are sections that touch")
+    }
+    if !code("FirstRunPanes.swift").contains("OWSections(gap: 10) {") { failures.append("the last pane of first-run setup must hold its cards in OWSections(gap: 10)") }
+    let settings = code("SettingsView.swift")
+    for line in [".padding(ThemeManager.drawsLines ? 0 : 18)", ".zIndex(1)"] where !settings.contains(line) {
+        failures.append("SettingsView must hold \"\(line)\": the lines run from edge to edge, and the first one lies under the selected tab's")
+    }
+
+    // The titlebar and the strip under it are one colour, or there is a band across the window's top.
+    let backdrop = code("OWBackdrop.swift")
+    for line in ["let strip: KeyPath<OWPalette, UInt32> = lines ? \\.pillFill : \\.page", "titlePlate.isHidden = !surfaces.isGlass && !lines",
+                 "background(ThemeManager.drawsLines ? OWColor.pillFill : OWColor.plate, ignoresSafeAreaEdges: [])"] where !backdrop.contains(line) {
+        failures.append("OWBackdrop must hold \"\(line)\": the titlebar and the tabs stand on one strip")
+    }
+    for name in ["OWTabBar.swift", "FirstRunView.swift"] where count(#"\.owTopStrip\(\)"#, in: code(name)) != 1 {
+        failures.append("\(name) must put what stands under the titlebar on .owTopStrip()")
+    }
+
+    // A mark takes no room in a theme of lines, but the spacing after it stays: its row takes that back,
+    // by the same number, or the text beside the mark stands further right than all other text.
+    var marks = 0
+    for (name, text) in sources where name != "OWLines.swift" {
+        let hung = captures(#"\.owMark\((?:width: \d+, )?spacing: (\d+)\)"#, in: text).map { $0[0] }.sorted()
+        let rows = captures(#"\.owMarkedRow\(spacing: (\d+)\)"#, in: text).map { $0[0] }.sorted()
+        marks += hung.count
+        if hung != rows { failures.append("\(name): each .owMark(spacing:) needs a row with .owMarkedRow of the same spacing; marks \(hung), rows \(rows)") }
+        if hung.count != count(#"\.owMark\("#, in: text) { failures.append("\(name): write .owMark(width: 14, spacing: 8), with plain numbers: this check reads them") }
+    }
+    if marks < 4 { failures.append("only \(marks) marks found: the check of the margin reads nothing") }
+
+    // Numbers, never another view: a branch around a tab would throw away what is typed in it.
+    if captures(#"(\bif\b|\bswitch\b)"#, in: code("OWLines.swift")).isEmpty == false || code("OWLines.swift").isEmpty {
+        failures.append("OWLines' modifiers must choose by a value and hold no branch: SwiftUI makes a new view for each side of one")
+    }
+    // A branch elsewhere is counted, so that a new one is looked at: two faces in OWBackdrop, the bar in a
+    // card's header, and the port's field, whose text is kept above it.
+    let known = 4
+    let branches = sources.reduce(0) { $0 + count(#"\bif !?(?:(?:ThemeManager\.)?drawsLines|lines)\b(?!\.)"#, in: oneSpaced($1.code)) }
+    if branches != known { failures.append("\(branches) branches ask how the windows are drawn, not \(known): choose a number or a colour instead, or make sure that nothing is typed or open inside, and count it here") }
+    // The face of a closed list, once: three copies of it drifted before.
+    let faces = sources.reduce(0) { $0 + count("\"chevron\\.up\\.chevron\\.down\"", in: $1.code) }
+    if faces != 1 { failures.append("the face of a closed list must be drawn by OWListFace alone (\(faces) found)") }
+    return failures
+}
diff --git a/app/Tests/HookTests/main.swift b/app/Tests/HookTests/main.swift
index d3dc6d3..622e223 100644
--- a/app/Tests/HookTests/main.swift
+++ b/app/Tests/HookTests/main.swift
@@ -52,6 +52,7 @@ failures += jqBundleFailures()
 failures += bundledLicencesFailures()
 failures += bundledFontFailures()
 failures += valueWidthFailures()
+failures += linesStructureFailures()
 failures += appWordsFailures()
 
 if failures.isEmpty {
~~~~

## Phase 5. Every window, one after the other

**Files:** as below, and two numbers in `LinesStructureChecks.swift`. The patch is applied file by file; after each
`swift build`, draw `autopaper` and look at the pictures named.

| Step | `take 5 \| git apply --include=… -` | Pictures | Look for |
|---|---|---|---|
| 5.1 | `'*DictationTab.swift'` | `settings-dictation-whole`, `-problems`, the two `-translation-…` | the dot and the wave in the margin; the overlay's settings on the text edge; the number of terms in ink; nothing cut at the right |
| 5.2 | none | `settings-voice-whole`, `-problems` | the long voice name, the volume's number |
| 5.3 | `'*AgentsTab.swift' --include='*IntegrationsCard.swift'` | `settings-agents-whole` | circles level with the agents' names, "Connect" whole beside each. No agent is connected here: the ticks and the second button are in 6.3 |
| 5.4 | none | `settings-advanced-whole`, `-problems` | the two dots, `:8000` at the right edge, the port's field |
| 5.5 | `'*GeneralTab.swift'` | `settings-general-whole`, `-problems`, the two `-translation-…` | logo in the margin, version on the name's line, the two engines' names in ink and their marks lighter than a title's, links underlined, banners' marks and spinner |
| 5.6 | `'*FirstRunView.swift' --include='*FirstRunPanes.swift'` | the nine `setup-…` | steps, title, rows, strip and Back on one edge; Next and Connect on the other. "Step 1 of 4" and the line under it are whole in the `-whole` pictures; the list names no picture as cut off |
| 5.7 | `'*VocabularyWindow.swift' --include='*ConfigManager.swift'` | `vocabulary`, `instructions`, `recording` | one line under the titlebar, no card, the editor's edge as dark as an empty checkbox's. Their text does not begin at 52 pt, and that is right |
| 5.8 | `'*LinesStructureChecks.swift'` | | |

Hands-Free's rows (the loudspeaker, "Calibrating", the list for silence, a block) are in no picture. They have the
same modifiers, which `linesStructureFailures()` reads; they are looked at on the laptop.

- **5.9** The gate, then 4.2 again into `$R/5-<theme>`. And `windows autopaper` into `$R/5-autopaper`: **66 pictures,
  exit 0.** A piece that is drawn past the window's edge is reported only there.
- **5.10** `feat(ui): every tab, setup and small window on one edge in lines`

**Differed:** the patch applied as written. Two numbers were added to it, both read only in a theme of lines:

- 5.5, `OWSign` in a row has a place 17 pt high, as its line of text. The two engine rows are aligned by the top, and the
  loudspeaker stood 1.7 pt above the middle of "Text to speech".
- 5.6, 15 pt above and below the title of setup's pane, not the design's 20. With 20 the first pane, both permissions
  missing, was 340 pt high in a place of 330 and scrolled by 10 pt, which it does in no theme of cards. The window stays 520 x 499.

**Differed:** 5.3, the circles stand in the middle of the agent's two lines, not level with its name. The table and the design ("top-aligned
as today") took today's row for one aligned by the top; it is centred, in setup and in Advanced's two rows too, and the patch leaves that alone.
Only hcGUI's circle, in the open Integrations, is on the first line, as today.

~~~~diff phase-5
diff --git a/app/Sources/OpenWhisperer/ConfigManager.swift b/app/Sources/OpenWhisperer/ConfigManager.swift
index 253f77d..860d72b 100644
--- a/app/Sources/OpenWhisperer/ConfigManager.swift
+++ b/app/Sources/OpenWhisperer/ConfigManager.swift
@@ -508,7 +508,7 @@ struct InstructionView: View {
             }
 
             HStack {
-                Button(action: {
+                let copy = Button(action: {
                     NSPasteboard.general.clearContents()
                     NSPasteboard.general.setString(instructions, forType: .string)
                     copied = true
@@ -517,6 +517,7 @@ struct InstructionView: View {
                     Label(copied ? "Copied!" : "Copy to Clipboard", systemImage: copied ? "checkmark" : "doc.on.doc")
                         .font(OWFont.body(11))
                 }
+                if ThemeManager.drawsLines { copy.buttonStyle(OWRowButtonStyle()) } else { copy }
                 Spacer()
             }
         }
diff --git a/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift b/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift
index 7885f3d..decf026 100644
--- a/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift
+++ b/app/Sources/OpenWhisperer/FirstRun/FirstRunPanes.swift
@@ -252,11 +252,13 @@ struct FirstRunAgentPane: View {
                             Image(systemName: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                 .font(.system(size: 10))
                                 .foregroundColor(result.ok ? OWColor.live : OWColor.danger)
+                                .owMark(spacing: 6)
                             Text(result.message)
                                 .font(OWFont.body(11))
                                 .foregroundColor(OWColor.ink)
                                 .fixedSize(horizontal: false, vertical: true)
                         }
+                        .owMarkedRow(spacing: 6)
                         // Codex silently skips untrusted hooks, so this is a hard blocker
                         // rather than a nicety. AGENTS.md promised "the setup window says
                         // so" for years while no setup window existed; this is that window.
@@ -280,7 +282,7 @@ struct FirstRunAgentPane: View {
             Image(systemName: isConnected ? "checkmark.circle.fill" : "circle")
                 .font(.system(size: 10))
                 .foregroundColor(isConnected ? OWColor.live : OWColor.inkFaint)
-                .frame(width: 14)
+                .owMark(width: 14, spacing: 8)
 
             VStack(alignment: .leading, spacing: 1) {
                 HStack(spacing: 4) {
@@ -307,8 +309,9 @@ struct FirstRunAgentPane: View {
 
             Button(isConnected ? "Reconnect" : "Connect") { connect(platform) }
                 .buttonStyle(OWRowButtonStyle(tinted: isConnected, urgent: !isConnected && isPresent))
-                .frame(width: 104)
+                .frame(width: 104, alignment: ThemeManager.drawsLines ? .trailing : .center)
         }
+        .owMarkedRow(spacing: 8)
     }
 
     private func connect(_ platform: Platform) {
diff --git a/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift b/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift
index bfa81c4..1386f5d 100644
--- a/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift
+++ b/app/Sources/OpenWhisperer/FirstRun/FirstRunView.swift
@@ -55,10 +55,12 @@ struct FirstRunView: View {
     private static let margin: CGFloat = 16
 
     private var page: some View {
-        VStack(alignment: .leading, spacing: 12) {
+        let lines = ThemeManager.drawsLines
+        let past = lines ? 0 : Self.margin
+        return VStack(alignment: .leading, spacing: lines ? 0 : 12) {
             VStack(alignment: .leading, spacing: 3) {
                 Text(selection.pane.title)
-                    .font(OWFont.body(15).weight(.semibold))
+                    .font(lines ? OWFont.title(15) : OWFont.body(15).weight(.semibold))
                     .foregroundColor(OWColor.ink)
                 Text(selection.pane.subtitle)
                     .font(OWFont.caption(11))
@@ -66,30 +68,33 @@ struct FirstRunView: View {
                     .fixedSize(horizontal: false, vertical: true)
             }
             .frame(maxWidth: .infinity, alignment: .leading)
+            .padding(lines ? EdgeInsets(top: 20, leading: OWLines.textEdge, bottom: 20, trailing: OWLines.trailing) : EdgeInsets())
             // Not on a card, so on glass it needs a plate: from the header down to just
             // below it and as wide as the window. It takes no room. Its lower edge gets the line
-            // the other plates have.
+            // the other plates have. In a theme of lines there is no margin around it to cover.
             .background {
                 OWColor.plate
                     .overlay(alignment: .bottom) {
                         if ThemeManager.surfaces.isGlass { OWColor.line.frame(height: 1) }
                     }
-                    .padding(.horizontal, -Self.margin).padding(.top, -Self.margin).padding(.bottom, -6)
+                    .padding(.horizontal, -past).padding(.top, -past).padding(.bottom, lines ? 0 : -6)
             }
             pane
         }
-        .padding(Self.margin)
+        .padding(lines ? 0 : Self.margin)
         .frame(maxWidth: .infinity, alignment: .leading)
     }
 
     // MARK: - Chrome
 
     private var header: some View {
-        HStack(spacing: 8) {
+        let lines = ThemeManager.drawsLines
+        let step = lines ? OWColor.accentDeep : OWColor.accent
+        return HStack(spacing: 8) {
             ForEach(FirstRunPane.allCases, id: \.self) { p in
                 Circle()
-                    .fill(p == selection.pane ? OWColor.accent
-                          : (p.rawValue < selection.pane.rawValue ? OWColor.accent.opacity(0.35)
+                    .fill(p == selection.pane ? step
+                          : (p.rawValue < selection.pane.rawValue ? step.opacity(lines ? 0.6 : 0.35)
                                                                   : OWColor.inkFaint.opacity(0.3)))
                     .frame(width: 7, height: 7)
             }
@@ -106,8 +111,7 @@ struct FirstRunView: View {
                 .foregroundColor(OWColor.inkSoft)
                 .help("Close setup. Everything here is also in Settings, and you can reopen this from the menu bar.")
         }
-        .padding(.horizontal, 16)
-        .padding(.vertical, 10)
+        .owChrome(vertical: 10)
     }
 
     @ViewBuilder
@@ -137,37 +141,40 @@ struct FirstRunView: View {
                 HStack(spacing: 8) {
                     Image(systemName: "exclamationmark.triangle.fill")
                         .font(.system(size: 10)).foregroundColor(OWColor.danger)
-                        .frame(width: 14)
+                        .owMark(width: 14, spacing: 8)
                     Text(problem.text).font(OWFont.caption(11)).foregroundColor(OWColor.ink)
                         .fixedSize(horizontal: false, vertical: true)
                     Spacer(minLength: 0)
                     Button("Try Again") { retry(problem.retry) }
                         .buttonStyle(OWRowButtonStyle())
                 }
+                .owMarkedRow(spacing: 8)
             }
             ForEach(Array(models.working.enumerated()), id: \.offset) { _, line in
                 HStack(spacing: 8) {
                     ProgressView().controlSize(.small).scaleEffect(0.6).frame(width: 14, height: 14)
+                        .owMark(width: 14, spacing: 8)
                     Text(line).font(OWFont.caption(11)).foregroundColor(OWColor.inkSoft)
                         .fixedSize(horizontal: false, vertical: true)
                 }
+                .owMarkedRow(spacing: 8)
             }
             if models.isReady {
                 HStack(spacing: 8) {
                     Image(systemName: "checkmark.circle.fill")
                         .font(.system(size: 10)).foregroundColor(OWColor.live)
-                        .frame(width: 14)
+                        .owMark(width: 14, spacing: 8)
                     Text("Speech and voice models ready.")
                         .font(OWFont.caption(11)).foregroundColor(OWColor.inkSoft)
                 }
+                .owMarkedRow(spacing: 8)
             }
         }
         .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
         // The window grows for more lines. Without this the strip gave way instead: the usual two
         // download lines fitted, several failures at once were drawn over the footer and the pane.
         .fixedSize(horizontal: false, vertical: true)
-        .padding(.horizontal, 16)
-        .padding(.vertical, 6)
+        .owChrome(vertical: 6)
     }
 
     private func retry(_ what: SetupModels.Retry) {
@@ -185,7 +192,7 @@ struct FirstRunView: View {
                     if let p = selection.pane.previous { selection.pane = p }
                 }
                 .buttonStyle(OWRowButtonStyle())
-                .frame(width: 90)
+                .frame(width: 90, alignment: ThemeManager.drawsLines ? .leading : .center)
             }
             Spacer()
             Button(selection.pane.isLast ? "Done" : "Next") {
@@ -196,9 +203,8 @@ struct FirstRunView: View {
                 }
             }
             .buttonStyle(OWPrimaryButtonStyle())
-            .frame(width: 110)
+            .frame(width: 110, alignment: ThemeManager.drawsLines ? .trailing : .center)
         }
-        .padding(.horizontal, 16)
-        .padding(.vertical, 10)
+        .owChrome(vertical: 10)
     }
 }
diff --git a/app/Sources/OpenWhisperer/Settings/AgentsTab.swift b/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
index e47b014..8cdef5a 100644
--- a/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/AgentsTab.swift
@@ -72,11 +72,13 @@ struct AgentsTab: View {
                             Image(systemName: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                 .font(.system(size: 10))
                                 .foregroundColor(result.ok ? OWColor.live : OWColor.danger)
+                                .owMark(spacing: 6)
                             Text(result.message)
                                 .font(OWFont.body(11))
                                 .foregroundColor(OWColor.ink)
                                 .fixedSize(horizontal: false, vertical: true)
                         }
+                        .owMarkedRow(spacing: 6)
                         // The post-connect step is a hard blocker, so it stays on screen
                         // instead of living in a tooltip.
                         if let step = result.step {
@@ -104,7 +106,7 @@ struct AgentsTab: View {
             Image(systemName: isConnected ? "checkmark.circle.fill" : "circle")
                 .font(.system(size: 10))
                 .foregroundColor(isConnected ? OWColor.live : OWColor.inkFaint)
-                .frame(width: 14)
+                .owMark(width: 14, spacing: 8)
 
             VStack(alignment: .leading, spacing: 1) {
                 HStack(spacing: 4) {
@@ -147,6 +149,7 @@ struct AgentsTab: View {
                     .accessibilityLabel("Disconnect \(platform.label)")
             }
         }
+        .owMarkedRow(spacing: 8)
     }
 
     /// Re-read on every appear: the voice is chosen on another tab, and changing it can
diff --git a/app/Sources/OpenWhisperer/Settings/DictationTab.swift b/app/Sources/OpenWhisperer/Settings/DictationTab.swift
index 8560e42..1c149f3 100644
--- a/app/Sources/OpenWhisperer/Settings/DictationTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/DictationTab.swift
@@ -77,8 +77,8 @@ struct DictationTab: View {
                         Circle()
                             .fill(OWColor.token(colour))
                             .frame(width: 7, height: 7)
-                            .shadow(color: OWColor.token(colour).opacity(0.5), radius: colour == \.warn ? 0 : 3)
-                            .frame(width: 16)
+                            .shadow(color: OWColor.token(colour).opacity(0.5), radius: colour == \.warn || ThemeManager.drawsLines ? 0 : 3)
+                            .owMark(width: 16, spacing: 8)
                         Text(now.label)
                             .font(OWFont.body(11))
                             .foregroundColor(OWColor.ink)
@@ -90,13 +90,14 @@ struct DictationTab: View {
                                 .frame(width: OWListFace.width)
                         }
                     }
+                    .owMarkedRow(spacing: 8)
 
                     if dictationManager.interactionMode == .handsFree {
                         HStack(spacing: 8) {
                             Image(systemName: "speaker.slash")
                                 .font(.system(size: 11))
                                 .foregroundColor(OWColor.inkSoft)
-                                .frame(width: 16)
+                                .owMark(width: 16, spacing: 8)
                             Text("Silence").font(OWFont.body(11))
                             Spacer()
                             OWMenuPicker(selection: $silenceThreshold,
@@ -107,6 +108,7 @@ struct DictationTab: View {
                                     dictationManager.recorder.silenceThresholdSeconds = TimeInterval(newValue)
                                 }
                         }
+                        .owMarkedRow(spacing: 8)
 
                         if !dictationManager.keywordDetector.permissionGranted {
                             Text("Hands-Free needs Speech Recognition. Grant it in General.")
@@ -142,11 +144,12 @@ struct DictationTab: View {
                         }
                         if dictationManager.isCalibrating {
                             HStack(spacing: 6) {
-                                ProgressView().controlSize(.small)
+                                ProgressView().controlSize(.small).owMark(spacing: 6)
                                 Text("Calibrating microphone…")
                                     .font(OWFont.caption())
                                     .foregroundColor(OWColor.warn)
                             }
+                            .owMarkedRow(spacing: 6)
                         }
                         if dictationManager.ttsPlaying {
                             HStack(spacing: 6) {
@@ -154,10 +157,12 @@ struct DictationTab: View {
                                     .font(.system(size: 9))
                                     // The colour of a reply read aloud, as the overlay's wave has it.
                                     .foregroundColor(OWColor.token(OverlayWaveState.speaking.colour))
+                                    .owMark(spacing: 6)
                                 Text("Say \"hold on\" to interrupt the reply")
                                     .font(OWFont.caption())
                                     .foregroundColor(OWColor.inkSoft)
                             }
+                            .owMarkedRow(spacing: 6)
                         }
                     }
                 }
@@ -167,7 +172,7 @@ struct DictationTab: View {
                     Image(systemName: "waveform")
                         .font(.system(size: 11))
                         .foregroundColor(overlay.isVisible ? OWColor.live : OWColor.inkFaint)
-                        .frame(width: 16)
+                        .owMark(width: 16, spacing: 8)
                     Text("Overlay").font(OWFont.body(11))
                     Spacer()
                     OWMenuPicker(
@@ -195,6 +200,7 @@ struct DictationTab: View {
                     )
                     .frame(width: OWListFace.width)
                 }
+                .owMarkedRow(spacing: 8)
 
                 overlaySettings
 
@@ -211,7 +217,7 @@ struct DictationTab: View {
     private var overlaySettings: some View {
         let off = !overlay.isVisible
         let keptNote = OverlayText.pinnedSettingNote(style: overlay.analyzerStyle)
-        return VStack(alignment: .leading, spacing: 6) {
+        return VStack(alignment: .leading, spacing: ThemeManager.drawsLines ? 10 : 6) {
             HStack(spacing: 6) {
                 Text(OverlayFace.settingLabel).font(OWFont.body(11)).dimmed(off)
                 OWInfoTip(text: OverlayFace.explanation, subject: OverlayFace.settingLabel)
@@ -255,7 +261,7 @@ struct DictationTab: View {
             }
             if !off, let keptNote { overlayNote(keptNote) }
         }
-        .padding(.leading, 24)
+        .owIndent(24)
     }
 
     /// A line under one of the overlay's settings, there only while it applies.
@@ -314,7 +320,7 @@ struct DictationTab: View {
                     if count > 0 {
                         Text("\(count) term\(count == 1 ? "" : "s")")
                             .font(OWFont.value())
-                            .foregroundColor(OWColor.inkSoft)
+                            .foregroundColor(OWColor.value)
                     }
                     Button("Edit…") { VocabularyWindow.show() }
                         .buttonStyle(OWRowButtonStyle())
diff --git a/app/Sources/OpenWhisperer/Settings/GeneralTab.swift b/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
index 77d3437..d337a54 100644
--- a/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
+++ b/app/Sources/OpenWhisperer/Settings/GeneralTab.swift
@@ -184,6 +184,7 @@ struct GeneralTab: View {
                         Button("Check now") { updates.checkNow() }
                             .buttonStyle(.link)
                             .foregroundColor(OWColor.link)   // else the ink colour every window sets
+                            .underline(ThemeManager.drawsLines, color: OWColor.checkboxBorder)
                             .font(OWFont.caption(11))
                     }
                 }
@@ -214,7 +215,7 @@ struct GeneralTab: View {
             VStack(alignment: .leading, spacing: 10) {
                 HStack(alignment: .top, spacing: 10) {
                     if let icon = NSApp.applicationIconImage {
-                        OWAppLogo(icon: icon, side: 40)
+                        OWAppLogo(icon: icon, side: ThemeManager.drawsLines ? 28 : 40).owMark(spacing: 10)
                     }
                     VStack(alignment: .leading, spacing: 2) {
                         Text("Open Whisperer")
@@ -229,15 +230,19 @@ struct GeneralTab: View {
                     VStack(alignment: .trailing, spacing: 2) {
                         Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                             .font(OWFont.value())
-                            .foregroundColor(OWColor.inkSoft)
+                            .foregroundColor(OWColor.value)
                         if let release = updates.available {
                             Button("\(release.version) available") { updates.openReleasePage() }
                                 .buttonStyle(.link)
                                 .foregroundColor(OWColor.link)   // else the ink colour every window sets
+                                .underline(ThemeManager.drawsLines, color: OWColor.checkboxBorder)
                                 .font(OWFont.caption(11))
                         }
                     }
+                    // Beside the name's line, whose letters are taller.
+                    .padding(.top, ThemeManager.drawsLines ? 6 : 0)
                 }
+                .owMarkedRow(spacing: 10)
 
                 OWInternalDivider()
 
@@ -269,19 +274,17 @@ struct GeneralTab: View {
 
     private func engineRow(icon: String, title: String, name: String, detail: String) -> some View {
         HStack(alignment: .top, spacing: 8) {
-            Image(systemName: icon)
-                .font(.system(size: 10, weight: .semibold))
-                .foregroundColor(OWColor.accentDeep)
-                .frame(width: 14)
+            OWSign(symbol: icon, inRow: true).owMark(width: 14, spacing: 8)
             VStack(alignment: .leading, spacing: 1) {
                 Text(title)
                     .font(OWFont.body(11))
                     .foregroundColor(OWColor.ink)
-                (Text(name).font(OWFont.value()) + Text(": " + detail).font(OWFont.caption(11)))
+                (Text(name).font(OWFont.value()).foregroundColor(OWColor.value) + Text(": " + detail).font(OWFont.caption(11)))
                     .foregroundColor(OWColor.inkSoft)
                     .fixedSize(horizontal: false, vertical: true)
             }
         }
+        .owMarkedRow(spacing: 8)
     }
 
     // MARK: - First-run signals
@@ -301,10 +304,12 @@ struct GeneralTab: View {
                         Image(systemName: "exclamationmark.triangle.fill")
                             .font(.system(size: 11))
                             .foregroundColor(OWColor.danger)
+                            .owMark(spacing: 6)
                         Text("Speech model failed to load")
                             .font(OWFont.body(11).weight(.semibold))
                             .foregroundColor(OWColor.ink)
                     }
+                    .owMarkedRow(spacing: 6)
                     Text(dictationManager.sttStatus ?? "Speech model failed to load.")
                         .font(OWFont.caption(11))
                         .foregroundColor(OWColor.inkSoft)
@@ -337,18 +342,19 @@ struct GeneralTab: View {
                     }
                     if ttsLoading {
                         HStack(spacing: 6) {
-                            ProgressView().controlSize(.small)
+                            ProgressView().controlSize(.small).owMark(spacing: 6)
                             Text(voiceLoadingLine)
                                 .font(OWFont.caption(11))
                                 .foregroundColor(OWColor.inkSoft)
                         }
+                        .owMarkedRow(spacing: 6)
                     }
                 }
             }
         } else if sttLoading || ttsLoading {
             OWCard {
                 HStack(spacing: 9) {
-                    ProgressView().controlSize(.small)
+                    ProgressView().controlSize(.small).owMark(spacing: 9)
                     VStack(alignment: .leading, spacing: 1) {
                         Text("Preparing models…")
                             .font(OWFont.body(11).weight(.semibold))
@@ -368,6 +374,7 @@ struct GeneralTab: View {
                     }
                     Spacer(minLength: 0)
                 }
+                .owMarkedRow(spacing: 9)
             }
         }
     }
@@ -391,10 +398,12 @@ struct GeneralTab: View {
                         Image(systemName: "speaker.slash.fill")
                             .font(.system(size: 11))
                             .foregroundColor(OWColor.warn)
+                            .owMark(spacing: 6)
                         Text("Replies are not spoken")
                             .font(OWFont.body(11).weight(.semibold))
                             .foregroundColor(OWColor.ink)
                     }
+                    .owMarkedRow(spacing: 6)
                     Text(serverManager.lastError)
                         .font(OWFont.caption(11))
                         .foregroundColor(OWColor.inkSoft)
@@ -425,10 +434,12 @@ struct GeneralTab: View {
                         Image(systemName: "speaker.slash.fill")
                             .font(.system(size: 11))
                             .foregroundColor(OWColor.warn)
+                            .owMark(spacing: 6)
                         Text("Replies are not spoken")
                             .font(OWFont.body(11).weight(.semibold))
                             .foregroundColor(OWColor.ink)
                     }
+                    .owMarkedRow(spacing: 6)
                     Text(serverManager.voiceStatusLine() + ".")
                         .font(OWFont.caption(11))
                         .foregroundColor(OWColor.inkSoft)
diff --git a/app/Sources/OpenWhisperer/Settings/IntegrationsCard.swift b/app/Sources/OpenWhisperer/Settings/IntegrationsCard.swift
index cb994c1..f164000 100644
--- a/app/Sources/OpenWhisperer/Settings/IntegrationsCard.swift
+++ b/app/Sources/OpenWhisperer/Settings/IntegrationsCard.swift
@@ -83,7 +83,7 @@ struct IntegrationsCard: View {
             Image(systemName: isConnected ? "checkmark.circle.fill" : "circle")
                 .font(.system(size: 10))
                 .foregroundColor(isConnected ? OWColor.live : OWColor.inkFaint)
-                .frame(width: 14)
+                .owMark(width: 14, spacing: 8)
                 .accessibilityHidden(true)
 
             VStack(alignment: .leading, spacing: 4) {
@@ -107,6 +107,7 @@ struct IntegrationsCard: View {
                 }
             }
         }
+        .owMarkedRow(spacing: 8)
     }
 
     private var checkAgain: some View {
diff --git a/app/Sources/OpenWhisperer/VocabularyWindow.swift b/app/Sources/OpenWhisperer/VocabularyWindow.swift
index a007a6c..dd28bc4 100644
--- a/app/Sources/OpenWhisperer/VocabularyWindow.swift
+++ b/app/Sources/OpenWhisperer/VocabularyWindow.swift
@@ -54,6 +54,8 @@ private struct VocabularyEditorView: View {
     @State private var text: String = (try? String(contentsOf: Paths.sttVocabulary, encoding: .utf8)) ?? ""
 
     var body: some View {
+        let lines = ThemeManager.drawsLines
+        let shape = RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6)
         VStack(alignment: .leading, spacing: 10) {
             Text("One term per line. Transcripts are fuzzy-corrected against these. Handy for names, jargon, and product names the model mishears.")
                 .font(OWFont.caption())
@@ -63,7 +65,10 @@ private struct VocabularyEditorView: View {
             TextEditor(text: $text)
                 .font(.body.monospaced())
                 .frame(minHeight: 220)
-                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
+                // The system's white or grey ground, or the flat page in a theme of lines.
+                .scrollContentBackground(lines ? .hidden : .automatic)
+                .background(shape.fill(lines ? OWColor.pickerBg : .clear))
+                .overlay(shape.stroke(lines ? AnyShapeStyle(OWColor.checkboxBorder) : AnyShapeStyle(.quaternary)))
                 .onChange(of: text) { _, newValue in save(newValue) }
         }
         .padding(16)
diff --git a/app/Tests/HookTests/LinesStructureChecks.swift b/app/Tests/HookTests/LinesStructureChecks.swift
index 5207a9a..542b03a 100644
--- a/app/Tests/HookTests/LinesStructureChecks.swift
+++ b/app/Tests/HookTests/LinesStructureChecks.swift
@@ -52,15 +52,15 @@ func linesStructureFailures() -> [String] {
         if hung != rows { failures.append("\(name): each .owMark(spacing:) needs a row with .owMarkedRow of the same spacing; marks \(hung), rows \(rows)") }
         if hung.count != count(#"\.owMark\("#, in: text) { failures.append("\(name): write .owMark(width: 14, spacing: 8), with plain numbers: this check reads them") }
     }
-    if marks < 4 { failures.append("only \(marks) marks found: the check of the margin reads nothing") }
+    if marks < 20 { failures.append("only \(marks) marks found: the check of the margin reads nothing") }
 
     // Numbers, never another view: a branch around a tab would throw away what is typed in it.
     if captures(#"(\bif\b|\bswitch\b)"#, in: code("OWLines.swift")).isEmpty == false || code("OWLines.swift").isEmpty {
         failures.append("OWLines' modifiers must choose by a value and hold no branch: SwiftUI makes a new view for each side of one")
     }
     // A branch elsewhere is counted, so that a new one is looked at: two faces in OWBackdrop, the bar in a
-    // card's header, and the port's field, whose text is kept above it.
-    let known = 4
+    // card's header, the port's field, whose text is kept above it, and the Copy button of the instructions.
+    let known = 5
     let branches = sources.reduce(0) { $0 + count(#"\bif !?(?:(?:ThemeManager\.)?drawsLines|lines)\b(?!\.)"#, in: oneSpaced($1.code)) }
     if branches != known { failures.append("\(branches) branches ask how the windows are drawn, not \(known): choose a number or a colour instead, or make sure that nothing is typed or open inside, and count it here") }
     // The face of a closed list, once: three copies of it drifted before.
~~~~

## Phase 6. The overlay and the picture modes

**Files:** comments in `TranscriptionOverlay.swift`, `SettingsControls.swift` and `scripts/screenshots.sh`. The overlay takes its
colours from the palette and its font from phase 2, so there is nothing to build, only to look at.

- **6.1** `take 6 | git apply -`, then the gate.
- **6.2** `overlay autopaper` into `$R/6-overlay` (47 scenes, light and dark), and `overlay lightglass` into
  `$R/6-overlay-lightglass` (`same "$R/2-overlay" …` names nothing but what 0.4 named). Look for:
  - red, green and gold can be told apart on both faces, over white, black and colour;
  - 26, 27, 30, 34, 35: "atlas speaks" on one line under the wave or the bars, the long name cut before "speaks";
  - 47: "Transcribing" whole on the badge;
  - 14, 15, 23, 35: on the filled face Paper is light, Ink dark, and text is read on both.
  The mode itself ends with an error when a scene with a name is not exactly one line higher.
- **6.3** `scripts/screenshots.sh "$R/6-shots" autopaper`: 14 pictures, `theme: autopaper` in `screenshots.txt`.
  Look at `agents` and `integrations`: Claude Code and Antigravity are connected there, so the ticks hang in the margin, "Reconnect" and the button beside it are
  whole, and no button has a fill of another colour. The logo is a white tile on Ink: known, question 8.
- **6.4** `chore(ui): the picture script and comments know Auto Paper`

**Differed:** 6.3 showed a fault that 2.3.0 has too, in every theme that follows the Mac: the dark pictures came after all the
light ones and showed what those had left behind. In `agents-dark` Integrations was open, because hcGUI had called for
`integrations-light`; in `dictation-dark` the overlay was "Off", because `overlay-light` had been staged. Mended in
`ScreenshotMode.swift`: light and dark of one picture before the next one, and the overlay last. `pictureModeFailures()`
holds the order. With a theme of one look the order is the same as before.

~~~~diff phase-6
diff --git a/app/Sources/OpenWhisperer/SettingsControls.swift b/app/Sources/OpenWhisperer/SettingsControls.swift
index 150779b..5e931fe 100644
--- a/app/Sources/OpenWhisperer/SettingsControls.swift
+++ b/app/Sources/OpenWhisperer/SettingsControls.swift
@@ -721,7 +721,7 @@ struct OWSlider: View {
     }
 }
 
-// MARK: - OWTextField (branded field — .roundedBorder draws a system bezel on cream)
+// MARK: - OWTextField (the app's own field: .roundedBorder draws the system's bezel)
 
 struct OWTextField: View {
     let placeholder: String
diff --git a/app/Sources/OpenWhisperer/TranscriptionOverlay.swift b/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
index c976b36..750b1ab 100644
--- a/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
+++ b/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
@@ -81,9 +81,9 @@ class TranscriptionOverlay: NSObject, NSWindowDelegate, ObservableObject {
     /// The system's glass (`NSGlassEffectView`, macOS 26 and later). Held as a plain view: the
     /// class does not exist before 26.
     private var glassView: NSView?
-    /// Tells when the window's look changes, on screen or not: Auto Glass and Cream follow the Mac. The
-    /// window is asked and not the content, which in the glass keeps the look it was given last
-    /// (`OWGlass.repaint`) and does not hear of the window's.
+    /// Tells when the window's look changes, on screen or not: Auto Glass, Auto Paper and Cream
+    /// follow the Mac. The window is asked and not the content, which in the glass keeps the look it was
+    /// given last (`OWGlass.repaint`) and does not hear of the window's.
     private var lookWatch: NSKeyValueObservation?
     /// True while the window is replaced by one with another face: that close is not the user's.
     private var isRebuilding = false
diff --git a/scripts/screenshots.sh b/scripts/screenshots.sh
index eaecb16..be9f98d 100755
--- a/scripts/screenshots.sh
+++ b/scripts/screenshots.sh
@@ -2,11 +2,11 @@
 # Draws the pictures for the README and the website: builds the app, and has it draw its own Settings
 # window and overlay into PNG files (`--render-screenshots`). Works on a Mac without a display.
 #
-#   scripts/screenshots.sh <folder> [theme]     theme: lightglass, darkglass, champagne, …
+#   scripts/screenshots.sh <folder> [theme]     theme: lightglass, darkglass, autopaper, …
 #
 # With no theme named the pictures are in Light Glass, as those in the README are. That is this script's
 # own choice, not the app's default: the default, Auto Glass (autoglass), follows the Mac, and such a
-# theme gives every picture twice, light and dark.
+# theme, as Auto Paper (autopaper) is too, gives every picture twice, light and dark.
 #
 # The app is run from a folder shaped like its bundle, where its fonts, its logo and its hooks are, and
 # with a home folder made for it, so that no setting of this Mac is read or changed.
~~~~

## Phase 7. Documents

**Files:** `AGENTS.md`, `README.md`, `docs/screenshots/*.png`.

- **7.1** `take 7 | git apply -`. If a phase came out differently, the text follows what was built. What was not
  seen on a display is not described as seen.
- **7.2** `scripts/screenshots.sh "$R/7-shots" && cp "$R"/7-shots/*.png docs/screenshots/` (seven files, Light Glass; the list stays
  out of the repo). Look at all seven beside the old ones. The website's copies are not touched.
- **7.3** The gate, and `windows autopaper` into `$R/7-autopaper` once more: 66 pictures, exit 0.
- **7.4** `docs: the themes of lines, the fonts, and new pictures`

**Differed:** 7.1, the patch applied as written, and these sentences of AGENTS.md were then changed to what was built. The README's are the patch's.

- The themes of lines: which controls have an edge and that a checkbox stands on the text's edge; that a few places in tabs and small
  windows ask `drawsLines` too; 15 pt around the title of a setup pane; and, new, whose the symbols are and where >| stands.
- The fonts: the heights measured in the pictures in place of "a few points longer"; which three windows keep the system's monospaced text;
  that an app's name in App Focus is not measured.
- The screenshots: the order from 6.3. "Don't undo": why the titlebar is a transparent one while the window stays solid.
- The link's sentence said "the solid themes" and then named another colour for three of them. Now "the other solid themes", in the patch of
  phase 8 too, where the line is context. Tried: 8 applies.

~~~~diff phase-7
diff --git a/AGENTS.md b/AGENTS.md
index 3bea541..f7c1004 100644
--- a/AGENTS.md
+++ b/AGENTS.md
@@ -288,11 +288,11 @@ Don't undo:
   - **Never logged, stored, put into Diagnostics or read aloud, and not in `/v1/state` nor any other answer,** which every account on the Mac can read. `callerNameFailures()` (HookTests) lists each place that touches it and fails on any other; no log call may hold `callerName`, an `item` of the queue or a `request` (`transcriptLogFailures()`), and the queue, its texts and a request are printed as ids and counts, into a file and by `dump()` too (`PrintsNoText`).
   - **Never made up.** Without `from` nothing is shown. The `speak` tool, Pi's tool and `/v1/audio/speech` take no name: a model asked for one invents it (`mcpServerFailures()`, `piSpeakToolFailures()`). The `User-Agent` never stands in for it: it says which program calls, not which agent speaks.
   - **It never stands alone, and never beside a message:** " speaks" is the app's (`OverlaySpeaker.speaks`, `.shown`), a text of its own that never gives way (`.fixedSize()`), so a long name is cut in front of it. In one text with the name it would be the first thing cut. That is what keeps a name from passing for the app's own words ("Not typed: …"); the app can't check a name. That a colon and a picture in it become a space only helps: letters that look like a colon stay, because names in Lisu need them. It has 32 characters at most, and 96 code points: some letters join without end into one character.
-  - **The overlay is one line higher while a name shows,** 59 pt instead of 44 (8 + wave 28 + 1 + line 14 + 8), and goes back to its height when the name goes. This reverses "the name never moves the window", for which the name stood in the row under a wave a quarter lower: the owner saw both on 28 Dec 2026 and took this one ("under the wave"). The wave and the badge are as without a name, and the width never changes. It grows and shrinks as for a dictation's text: the row reports its height (`TopHeightKey`), `applyHeight` takes it through the animator, and `growsDown` says which edge stays put. In LED Bars the row is the height the user gave the bars, plus the same line (84 → 99 pt): the bars keep their height and stand as they are (`barsHeight`), the line reports its own height (`NameHeightKey`), and it is outside of `WaveformBar`, so it is not drawn again for the sound. Every style is fitted (`applyHeight`), or a change of style, a new face or an overlay hidden while a name shows would leave the window one line off. Never by more than the line: it has a fixed height and is cut there. Tried with Thai, Hindi, Tamil, Tibetan, Arabic, Urdu, Japanese and stacked accents: 15 pt each time, a high accent and a deep foot lose their tip. (On macOS 27 a line of this font is 14 pt high in every one of them without the fixed height too; it is there for a macOS or a font that does it otherwise.) `--render-overlay` stages every scene with a name without it too, and fails when it is not exactly `OverlayMetrics.nameLine` higher, not as wide, or draws something else above the line, or draws the same with another name (the line is there and shows nothing); a scene in which no name may show must be the same picture. The heights were also tried in the real window, off screen, with a name that came and went through a change of style, face and theme, Hide and Show, a recording, a message and drags of the edges. **Not seen on a display:** the growth itself.
+  - **The overlay is one line higher while a name shows,** 59 pt instead of 44 (8 + wave 28 + 1 + line 14 + 8), and goes back to its height when the name goes. This reverses "the name never moves the window", for which the name stood in the row under a wave a quarter lower: the owner saw both on 28 Dec 2026 and took this one ("under the wave"). The wave and the badge are as without a name, and the width never changes. It grows and shrinks as for a dictation's text: the row reports its height (`TopHeightKey`), `applyHeight` takes it through the animator, and `growsDown` says which edge stays put. In LED Bars the row is the height the user gave the bars, plus the same line (84 → 99 pt): the bars keep their height and stand as they are (`barsHeight`), the line reports its own height (`NameHeightKey`), and it is outside of `WaveformBar`, so it is not drawn again for the sound. Every style is fitted (`applyHeight`), or a change of style, a new face or an overlay hidden while a name shows would leave the window one line off. Never by more than the line: it has a fixed height and is cut there. Tried in 2.3.0, with Outfit, in Thai, Hindi, Tamil, Tibetan, Arabic, Urdu, Japanese and stacked accents: 15 pt each time, a high accent and a deep foot lose their tip. (On macOS 27 a line of this font is 14 pt high in every one of them without the fixed height too; it is there for a macOS or a font that does it otherwise.) `--render-overlay` stages every scene with a name without it too, and fails when it is not exactly `OverlayMetrics.nameLine` higher, not as wide, or draws something else above the line, or draws the same with another name (the line is there and shows nothing); a scene in which no name may show must be the same picture. The heights were also tried in the real window, off screen, with a name that came and went through a change of style, face and theme, Hide and Show, a recording, a message and drags of the edges. **Not seen on a display:** the growth itself.
   - **`OverlaySpeaker.shown` alone says when it shows,** and nothing else reads the name: in a style that shows names, while its text is read aloud, not during a recording, never beside a message of the app. The pause bar of Hands-Free is left out meanwhile: it is empty then, and under the name it would read as a line drawn under it. A name keeps nothing on screen by itself: with "Show only while active" the overlay stays for the reply. **A recording hides it only once it has lasted 0.2 s** (`OverlayPresence.appearDelayForRecording`, the wait a recording has before it brings the overlay on screen): a shortcut with the trigger key during a reply (Ctrl+C with Ctrl as the key) is a recording for that moment, and the name went and came back with it, and the overlay's height too. `timeRecording` gives the rule 0 and then 0.2 s, never a clock.
   - **`Text(verbatim:)`, never `Text("\(name) speaks")`,** which SwiftUI reads as Markdown: another program wrote the name (`speakerLineFailures()`, HookTests).
   - The grip lies above the wave, with a name as without: the highest bar passes under it and is not covered (scene 31).
-  - 84 pt for the name at 180 wide under the wave, about 14 letters, and about 20 under the bars; the rest of a longer one is "…", and in full in the tooltip and VoiceOver. Those say "atlas speaks" while the badge says Speaking, and with another badge its word first: "Listening. atlas speaks" (`OverlaySpeaker.state`).
+  - 82 pt for the name at 180 wide under the wave, about 14 letters, and about 20 under the bars; the rest of a longer one is "…", and in full in the tooltip and VoiceOver. Those say "atlas speaks" while the badge says Speaking, and with another badge its word first: "Listening. atlas speaks" (`OverlaySpeaker.state`).
 - **On the filled face the line has a plate of its own in LED Bars:** that face lets a quarter of the page through in a dark theme, and page text ran into the name in the pictures, though the contrast passed. On glass the dark plate under the bars is enough.
 - **In a picture the speaking wave stands at one moment** (`stillMoment`; the sound of the other styles and the pause bar likewise: `stillBands`, `stillPause`), so two pictures of it can be compared: the same in all but one, whose crest is under the grip. Through 2.2.1 it was drawn by the clock and every picture of it was another one.
 
@@ -311,9 +311,9 @@ Don't undo:
 
 ### Theming (2.0.1; glass in the windows, 2.2.1)
 
-Nine themes live in pure `OWTheme` (`OpenWhispererKit`): **Auto Glass** (Light Glass or Dark Glass, as the Mac is set; the default from 2.3.0, owner, 28 Dec 2026: "yes please"), **Light Glass** (the default of 2.2.1), **Dark Glass**, **Cream** (the original identity; it follows the Mac too) and the ports of the Authé design system's palettes, Light, Dark, Pastel, Champagne and Sky (`apps/authe-app/app/globals.css` — `:root`, `.dark`, `.pastel`, `.champ`, `.sky-champ`, defined in OKLCH and converted to sRGB). `ThemeManager` stores the choice in `ui_theme` whenever one is picked, the one in force included, sets each window's own appearance and ground (`ThemeManager.style`, which every window the app makes must go through; deliberately not `NSApp.appearance`, which drew a white block behind the menubar icon), and repaints its windows plus the overlay's face. The order of the cases is the order of the picker, and the default leads it. A copy with nothing stored moves to the new default; there is no migration, and none may be added: `ui_theme` is there only when somebody picked a theme, so a stored `lightglass` was chosen and is kept.
+Twelve themes live in pure `OWTheme` (`OpenWhispererKit`): **Auto Glass** (Light Glass or Dark Glass, as the Mac is set; the default from 2.3.0, owner, 28 Dec 2026: "yes please"), **Light Glass** (the default of 2.2.1), **Dark Glass**, **Auto Paper** (Paper or Ink, as the Mac is set), **Paper** and **Ink** (see "The themes of lines"), **Cream** (the original identity; it follows the Mac too) and the ports of the Authé design system's palettes, Light, Dark, Pastel, Champagne and Sky (`apps/authe-app/app/globals.css` — `:root`, `.dark`, `.pastel`, `.champ`, `.sky-champ`, defined in OKLCH and converted to sRGB). `ThemeManager` stores the choice in `ui_theme` whenever one is picked, the one in force included, sets each window's own appearance and ground (`ThemeManager.style`, which every window the app makes must go through; deliberately not `NSApp.appearance`, which drew a white block behind the menubar icon), and repaints its windows plus the overlay's face. The order of the cases is the order of the picker, and the default leads it. A copy with nothing stored moves to the new default; there is no migration, and none may be added: `ui_theme` is there only when somebody picked a theme, so a stored `lightglass` was chosen and is kept.
 
-**A window in a glass theme,** from the back to the front: the glass, a wash of the page colour (`OWSurfaces`), and on that the cards and plates that text stands on. The glass comes from `OWGlass`, the same for the overlay and the windows: the system's on macOS 26 and later, a blur before. `OWGlass.windowsUseSystemGlass = false` gives the windows the blur on every macOS and leaves the overlay alone: the first thing to try if a whole window of glass looks wrong. The backdrop (`OWBackdropView`, put behind the root view by `.owWindowBackdrop()`) draws glass, wash and a plate under the window's title, or the plain page colour in a solid theme.
+**A window in a glass theme,** from the back to the front: the glass, a wash of the page colour (`OWSurfaces`), and on that the cards and plates that text stands on. The glass comes from `OWGlass`, the same for the overlay and the windows: the system's on macOS 26 and later, a blur before. `OWGlass.windowsUseSystemGlass = false` gives the windows the blur on every macOS and leaves the overlay alone: the first thing to try if a whole window of glass looks wrong. The backdrop (`OWBackdropView`, put behind the root view by `.owWindowBackdrop()`) draws glass, wash and a plate under the window's title, or the plain page colour in a solid theme; in a theme of lines the strip under the title too.
 
 **What is known of the glass on a display:** the owner used 2.2.1 on his laptop and said "glass windows is great, it could be slightly more see-through, but is great" (28 Dec 2026). That is all; no other detail of it is known to have been looked at, and the washes lowered for it ("Numbers" below) have not been seen on a display. Pictures drawn off screen cannot show the glass: there `NSGlassEffectView` draws an opaque fill. The opacities in `OWSurfaces` and the two tints in `OWGlass` are set by eye from pictures without it.
 
@@ -322,7 +322,18 @@ Nine themes live in pure `OWTheme` (`OpenWhispererKit`): **Auto Glass** (Light G
 - **Light and dark have their own wash** (`OWSurfaces.lightGlass`, `.darkGlass`). With one for both, Dark Glass over a white desktop was grey mud, or Light Glass was hardly glass.
 - **The first to tune on a display: the two washes,** then the card line (`line`, and its fade to 0.6 in `OWCardFace`), then the two tints. All by eye; for the frosted look only a simulation of the blur was looked at. Palettes and opacities may go as far as `OWThemeChecks` lets them.
 
-**The windows are looked at in pictures too:** `OpenWhisperer --render-windows <folder>` (`WindowSnapshotMode.swift`; what it shares with `--render-overlay` is in `SnapshotDrawing.swift`). In the stored theme, light and dark for one that follows the Mac: each Settings tab as it opens and at its full height (`-whole`), each pane of first-run setup likewise, the states with something wrong (`-problems`), seven with the translation model (it is downloaded, in General, Dictation and Advanced; it was not, in Advanced; it loads, in Dictation and Advanced; it failed, in General), and Custom Vocabulary, Record Voice & Text and one agent's setup instructions; 33 pictures (twice as many with nothing stored: the default follows the Mac), each over a white, a black and a coloured page of sharp text, and a list of sizes. In a glass theme the glass is taken out of the real backdrop (`dropGlass`) and its own wash and plates stay, so the page behind is sharp: the worst case for reading. Run it from the app's bundle: elsewhere the fonts and the logo are missing, and the sizes are wrong. Run it after any change to a window, and look at the pictures. Through 2.3.0 some `-whole` and `-problems` pictures had a line one pixel high without a plate, where the titlebar ends: their content ended on half a point. Now it never does (`WholePoints`, below), and the line is gone.
+**The themes of lines: Auto Paper, Paper and Ink** (the owner, 30 Dec 2026, of a concept page: "I like the simplification,lighter frame and lines, fonts/ layout etc. go for it"; the third one, which follows the Mac, on 31 Dec: "2. yes"). A window is one flat page: a line across it between two groups of settings in place of cards, a line under the selected tab in place of the filled pill, controls drawn with thin edges, and every mark in the left margin, so that in Settings and in first-run setup every text begins 52 pt from the edge. A small window has no marks, and so no such margin. The rows, their words and their order are those of every other theme.
+- **`OWTheme.structure` (Kit: `cards` or `lines`) says it,** the app asks `ThemeManager.drawsLines`, and the measures stand in `OWLines.swift`. What reads it: `OWCard`, `OWCardFace`, `OWCardHeader`, `OWSign`, `OWSections`, the tab bar, the controls of `SettingsControls.swift`, six tokens of `OWColor`, the titlebar, and first-run setup.
+- **One page, one other ground.** `page`, `surface` and `pickerBg` are one colour, so a control is told by its edge. `pillFill` is the other: a button, and the strip with the window's title and the tabs. Gold is what is chosen or ticked (the selected tab's line, a filled checkbox, the slider), setup's dots, the button for the next step, and the words or sign of what can be done ("Grant", "Reconnect", the play button). Every small button is the same grey: only its words have a colour, and `owStructureFailures()` holds them at 4.5:1 on it, held down too. The gold and the three colours of state are those of Light Glass and Dark Glass.
+- **Not seen on a display:** all of it. It was looked at in pictures drawn off screen. The first to tune: `line`, the gap of 20 and 23 pt around a section, and the size of the symbols in the margin (13 pt). A build made on this Mac records the SDK 14.0 and a release a newer one, and macOS 26 and later may draw the titlebar and its own controls differently for the two: what looks wrong there is looked at in a build from GitHub first.
+
+**The fonts** (the owner, 30 Dec 2026: "lets leave the old fonts behind us, and use the new ones"). Hanken Grotesk for all text, Fraunces for titles, and the system's monospaced face for a value, in every theme. `OWFont` (`Theme.swift`) is the only place that names a font.
+- **A value takes `OWFont.value()`:** what the user chose or the app measured, alone in its place (a mode, a key, a language, a port, a version, a count, the name of an engine). Not a number in a sentence, not the rows of an open list. `valuesAreMono` limits it to some themes in one line. A value that stands alone, not in a list, takes `OWColor.value` too: ink on the flat page, grey on a card. `valueWidthFailures()` (HookTests) measures every choice of the lists against its room: one that is cut ends in "…", and no picture reports that.
+- **The overlay's text takes `OWFont.overlay(_:)`,** which is not scaled with the windows.
+- **A font that is not found is never reported:** SwiftUI draws in the system's font. `bundledFontFailures()` (HookTests) holds the names against the files, the files against what is registered and what `build-dmg.sh` copies, and each file against its licence and its row in the notices, by the name of the project; the picture modes end with an error (`OWFont.missingNote`).
+- Through 2.3.0 the text font was Outfit. Hanken Grotesk's lines are up to 1 pt higher in the windows, so some windows are a few points longer; the overlay's name line is 14 pt in both.
+
+**The windows are looked at in pictures too:** `OpenWhisperer --render-windows <folder>` (`WindowSnapshotMode.swift`; what it shares with `--render-overlay` is in `SnapshotDrawing.swift`). In the stored theme, light and dark for one that follows the Mac: each Settings tab as it opens and at its full height (`-whole`), each pane of first-run setup likewise, the states with something wrong (`-problems`), seven with the translation model (it is downloaded, in General, Dictation and Advanced; it was not, in Advanced; it loads, in Dictation and Advanced; it failed, in General), and Custom Vocabulary, Record Voice & Text and one agent's setup instructions; 33 pictures (twice as many with nothing stored: the default follows the Mac), each over a white, a black and a coloured page of sharp text, and a list of sizes. In a glass theme the glass is taken out of the real backdrop (`dropGlass`) and its own wash and plates stay, so the page behind is sharp: the worst case for reading. Run it from the app's bundle: elsewhere it ends with an error, since the fonts are missing. Run it after any change to a window, and look at the pictures. Through 2.3.0 some `-whole` and `-problems` pictures had a line one pixel high without a plate, where the titlebar ends: their content ended on half a point. Now it never does (`WholePoints`, below), and the line is gone.
 
 **All three picture modes draw at two pixels per point** (`SnapshotDrawing.actAsOnADisplay`, before the first window is made): on a Mac with no display a window's answer is one, and every text was blurred (`--render-windows` and `--render-overlay` through 2.2.1). At two, layout falls on half points, as on a display of that kind, so a few heights are up to a point less than in the lists of 2.2.1. The lists give points, halves written out, and the pixels of the file. No size shows a blurred text, so each mode asks every window it draws what it was told (`SnapshotDrawing.blur`) and ends with an error when that is not two. The five faults the modes look for (cut off, does not fill, still scrolls, drawn past the edge, blurred) were each put in and seen to be reported (28 Dec 2026).
 
@@ -333,24 +344,28 @@ Nine themes live in pure `OWTheme` (`OpenWhispererKit`): **Auto Glass** (Light G
 Don't undo:
 - **A window is see-through only while it holds a backdrop that draws glass** (`ThemeManager.paintGround`), and is put back whole when the theme is solid. Glass was tried in the windows on 31 Jul 2026 and reverted the same day: raw desktop in the titlebar, no place to drag by, no visible edge. Now the content runs under the titlebar and the backdrop fills it, something is drawn at every point, the backdrop answers for the press that moves the window, and the background is white at 0.001, not `.clear`. `appWindowFailures()` (HookTests) fails on a titled window without the backdrop, on any other file that sets these properties, and on glass made outside `OWGlass`.
 - **`.fullSizeContentView` is on in every theme,** the solid ones too, so a change of theme moves nothing and changes no window's size. Content starts below the titlebar by SwiftUI's safe area. `style` puts the frame back after setting it: AppKit makes a window shorter by its titlebar there.
 - **A window's content is a whole number of points high** (`WholePoints` in `owWindowBackdrop()`). A window has no other size, and it centres content that ends on half a point. With that half point above it the content no longer touches the titlebar, so the backdrop stopped there: a titlebar without a ground, in a glass theme the bare desktop. Whether the half point fell above or below was only a matter of rounding. Seen on 31 Dec 2026 in two pictures of whole tabs, when the new fonts changed their heights; first-run setup's window takes its height from its text, so it could have had it too.
-- **Text never stands on bare glass.** A new pane goes in an `OWCard`; a strip without a card takes `.owPlate()`; a small window's content takes `.owGlassCard(inset:)`. `OWThemeChecks` holds every text pair at 4.5:1 on card and plate over a black and over a white desktop, as if the glass did not blur. `OWColor.page` and `.surface` stay solid (help bubbles, open lists, the overlay's plates are filled with them); `.plate` and `.card` are the see-through ones.
-- **Every card is drawn by `OWCardFace`,** in Settings and in the small windows. In a glass theme its champagne line is the only thing that tells a white card from a white desktop, and there is no shadow under a see-through fill: it would grey the card.
+- **Text never stands on bare glass.** A new pane goes in an `OWCard`; a strip without a card takes `.owPlate()`; a small window's content takes `.owGlassCard(inset:)`; what stands right under the titlebar takes `.owTopStrip()`. `OWThemeChecks` holds every text pair at 4.5:1 on card and plate over a black and over a white desktop, as if the glass did not blur. `OWColor.page` and `.surface` stay solid (help bubbles, open lists, the overlay's plates are filled with them); `.plate` and `.card` are the see-through ones.
+- **Every card is drawn by `OWCardFace`,** in Settings and in the small windows. In a glass theme its champagne line is the only thing that tells a white card from a white desktop, and there is no shadow under a see-through fill: it would grey the card. In a theme of lines it draws no card, only the line above the section.
+- **What a theme of lines changes is a number or a colour, never another view** (`OWLines.swift`): a branch around a tab or a field throws away what is typed in it when the theme is changed. The branches there are stand around pieces that hold nothing, with one exception: the port's field, whose text `PortField` keeps above the branch. `linesStructureFailures()` counts them, so a new one is a decision.
+- **A mark beside a text takes `.owMark(width:spacing:)`, its row `.owMarkedRow(spacing:)`, with the same number.** In a theme of lines the mark takes no room and its row gives back the gap; in the others both change nothing. A new pane's groups stand in `OWSections`. `linesStructureFailures()` (HookTests) holds this, and that no view asks for a theme by name.
+- **A theme of lines is never glass:** its text stands on no card and no plate, and on glass that is the desktop (`owStructureFailures()`, Kit).
+- **The first section's line falls on the line under the tabs** (`OWCardFace` stands 1 pt higher), and the tab bar lies over the page (`.zIndex(1)`), or the selected tab's line is cut in half.
 - **`warn` stays more orange than `accentDeep` in the glass themes.** Their first palettes had the two almost alike, and a warning beside gold links read as one more link.
-- **The details of the controls follow the theme, not the glass** (`ThemeManager.isGlassTheme`: card line and corner, slider track, list border and arrows, links), so they stay with Reduce Transparency, whose users need to see them most. `surfaces.isGlass` is only for what is see-through.
+- **The details of the controls follow the theme, not the glass** (`ThemeManager.isGlassTheme`: card line and corner, slider track, list border and arrows, links; `drawsLines` likewise), so they stay with Reduce Transparency, whose users need to see them most. `surfaces.isGlass` is only for what is see-through.
 - **No glass on glass,** and popovers, menus and alerts stay the system's own, solid. An alert takes the windows' appearance (`ThemeManager.styleAlert`), or it opens white over Dark Glass on a light Mac.
 - **What stands in the glass has the look of its window, light or dark, whatever is behind the window** (`OWGlass.repaint`, 2.3.0). `NSGlassEffectView` puts its content in a private view and gives that an appearance of its own; its debug text says `adaptiveAppearance=on`, so it may choose light or dark by what is behind it. The tint is not in there, nor is the window's title. Auto Glass has a palette for each look, so on a light Mac, over a dark window, it would get a black title on a near-black plate in Settings, and dark plates on a light tint in the overlay (Light Glass and Dark Glass have one palette, only the strength of the wash would change). **That the glass does this behind a view as large as ours was not seen on a display;** its private view was switched by hand, in windows that are never shown, and the wrong look came out: in Auto Glass in the windows and in the overlay, in Light Glass and Dark Glass only as another strength of the wash in the windows. With the fix it no longer does. The glass was read on macOS 27.2 only.
   - The content stands in a view that `OWGlass.system` makes, and that view has the window's appearance: a view's own wins over the glass's. Tint and appearance are set in one call. Nobody else gives a view a look. Not the content itself: taken out of the glass for a solid theme it would keep the old look, and in Cream the window's ground stayed light on a dark Mac (tried).
   - A view with a look of its own does not hear that the Mac changed. So `OWBackdropView`, which stands outside the glass, repaints it for the windows, and the overlay watches its window's `effectiveAppearance` (`lookWatch`). Through 2.2.1 the overlay heard of it from its content; without the watch it now keeps the old look until a theme is picked (tried).
   - There is no public switch for it: the header offers `style`, `tintColor`, `cornerRadius` and `contentView` in the SDK of 26.5, and `effectIsInteractive` besides in that of 27.2. `_adaptiveAppearance` is private. `glassLookFailures()` and `overlayWindowFailures()` (HookTests) hold the lines and that no condition stands around them; that the content is pinned into the holder shows only in the pictures.
 - **Reduce Transparency makes every window solid, Increase Contrast every card and plate** (`OWSurfaces`), also while a window is open.
-- **What a theme is stands in exhaustive switches** (`OWTheme.appearance`, `isGlass`), never behind a `default:`, which gave every new theme light controls. **Raw values are written out in lowercase:** `parse` lowercases what it reads, so an implicit `darkGlass` would never be found again.
+- **What a theme is stands in exhaustive switches** (`OWTheme.appearance`, `isGlass`, `structure`), never behind a `default:`, which gave every new theme light controls. **Raw values are written out in lowercase:** `parse` lowercases what it reads, so an implicit `darkGlass` would never be found again.
 - **`ThemeManager`'s palettes are observed** (`ObservationRegistrar`, by hand: `@Observable` and `@Published` exclude each other), so every view that reads an `OWColor` is drawn again. Through 2.2.0 only the views a change reached from the root were: a card's header kept the old theme's colours until its tab was left.
 - **`OWColor`'s tokens are computed `var`s, never `let`.** A `static let` caches once per process, which would freeze the palette at launch. The same trap bit the wave's three gradients (`OverlayWave`) — they were `static let` and kept drawing the old theme's colours until relaunch.
 - **Anything derived from `OWColor` must be recomputed, not stored.** `CALayer` colours and the glass's tint resolve immediately and need an explicit repaint: `TranscriptionOverlay.refreshTheme()`, `OWGlass.repaint`. A page colour is read in the window's appearance (`OWGlass.page(in:)`): the light palette alone is wrong for Auto Glass on a dark Mac.
-- **Contrast is unit-tested.** `OWThemeChecks` holds every text pair to 4.5:1 in every theme; Cream's `accentDeep` is `0x836334` for it. In the glass themes the edge of a checkbox is held at 3:1 too.
+- **Contrast is unit-tested.** `OWThemeChecks` holds every text pair to 4.5:1 in every theme; Cream's `accentDeep` is `0x836334` for it. In the glass themes the edge of a checkbox is held at 3:1 too, and in the themes of lines, where the strip with the tabs has pairs of its own.
 - **`--render-windows` and `--render-screenshots` work in an empty home folder of their own** (`SnapshotHome.enter`, before anything else, the only caller of `Paths.useStandIn`; removed at the end), with a recorder that never asks (`skipPermissionCheck`), no Accessibility watch, and a server and models that are only said to run (`ServerManager.stage`). A tab that opens is not passive: it asks for the microphone, stores what it has just read, and fetches a chosen voice's model. `pictureModeFailures()` (HookTests) holds each of these for both, that all three modes draw at two pixels per point, that `scripts/screenshots.sh` refuses the settings folder, that every Settings tab is in the screenshots, and that every titled window the app makes is drawn by `--render-windows`: a new window gets a `make()` that `show` uses too, and a scene.
-- **A link takes `.foregroundColor(OWColor.link)`.** The ink colour that `.owWindowBackdrop()` sets for labels without a colour reaches `.buttonStyle(.link)` too, and "Check now" looked like plain text (found in the pictures). It is the system's blue in the solid themes and `accentDeep`, which the contrast checks cover, in a glass theme.
+- **A link takes `.foregroundColor(OWColor.link)`.** The ink colour that `.owWindowBackdrop()` sets for labels without a colour reaches `.buttonStyle(.link)` too, and "Check now" looked like plain text (found in the pictures). It is the system's blue in the solid themes, `accentDeep`, which the contrast checks cover, in a glass theme, and the ink colour in a theme of lines, where a line under it says that it is a link.
 - **First-run setup's download strip keeps its height** (`.fixedSize` in `FirstRunView`), and the window grows with it. Through 2.2.0 several failures at once were drawn over the footer; the usual two download lines fitted.
 
 ### Integrations (Settings → Agents, 2.2.1)
diff --git a/README.md b/README.md
index d720910..834b7a6 100644
--- a/README.md
+++ b/README.md
@@ -378,7 +378,7 @@ Everything else lives in the **Settings** window, across five tabs. **⌘,** ope
 
 **Dictation**
 - **Mode** — Hold-to-Talk (default), Press-to-Talk, or Hands-Free, with the trigger key (Ctrl, fn, Option, Cmd)
-- **Overlay** — off, or pick a style: Wave (default), LED Bars, Graph, Curtain. At rest it is a badge and a wave, 180 × 44 points. With Wave, both are red while recording and green while a text is read aloud; while Hands-Free waits for its start word they have the theme's accent colour, gold in Light Glass and Dark Glass. The text of a dictation is shown in full, wrapped; the overlay grows for it, up to half the screen, then the text scrolls: upward at the bottom of the screen, downward at the top. A drag anywhere on it moves it, and its place is kept. A click on a dictation copies it; a click on the overlay never takes the keyboard from the app in front. With Wave, only its width is set by dragging an edge
+- **Overlay** — off, or pick a style: Wave (default), LED Bars, Graph, Curtain. At rest it is a badge and a wave, 180 × 44 points. With Wave, both are red while recording and green while a text is read aloud; while Hands-Free waits for its start word they have the theme's accent colour, gold in Light Glass, Dark Glass, Paper and Ink. The text of a dictation is shown in full, wrapped; the overlay grows for it, up to half the screen, then the text scrolls: upward at the bottom of the screen, downward at the top. A drag anywhere on it moves it, and its place is kept. A click on a dictation copies it; a click on the overlay never takes the keyboard from the app in front. With Wave, only its width is set by dragging an edge
 - **Who speaks is shown in the overlay.** While a text is read aloud, a line under the wave names its speaker, "atlas speaks" for example, and the overlay is one line higher. With LED Bars the line is under the bars, which keep their height. Shown only when the program that sent the text gives a name. hcGUI gives one since its release 1.4.0; the agents connected in Settings → Agents give none. With Wave and LED Bars only: Graph and Curtain show no name
 - **Dictations kept in view** — none (default), or the last one, two or three, under the wave. With none, a dictation's text stays 8 to 20 seconds. The grip that appears at the overlay's top edge sets the same
 - **Overlay face** — **Glass** (default) shows what is behind the overlay; text and wave sit on plates of the theme's colour. **Theme colour** fills the whole overlay, as before 2.2.0. With Reduce Transparency on in macOS, the overlay is always filled
@@ -402,7 +402,7 @@ The light is also green while such a program has an open stream: a connection on
 
 **Advanced** — model status (Whisper STT / spoken replies), **Translate to English** (it swaps the speech model, so it lives with the model settings), the TTS server and port (connected agents follow a changed port), delete downloaded models, remove the old Kokoro and Supertonic-3 files (shown only while they are on disk), the events log, and Copy Diagnostics.
 
-**General** (the logo tab, on the right) — version and engine summary, first-run and model-loading progress, **Themes** (Auto Glass, the default · Light Glass · Dark Glass · Cream · Light · Dark · Pastel · Champagne · Sky; Auto Glass and Cream follow the light and dark setting of the Mac, the others never change; on macOS 14 and 15 a blur takes the place of the glass, which comes with macOS 26; with Reduce Transparency on in macOS, every window is filled), launch at login, the daily update check (with **Check now**), and the permission list (Accessibility, Microphone, and Speech Recognition in Hands-Free). Each permission row opens the matching System Settings pane; the logo tab is badged whenever a grant is missing.
+**General** (the logo tab, on the right) — version and engine summary, first-run and model-loading progress, **Themes** (Auto Glass, the default · Light Glass · Dark Glass · Auto Paper · Paper · Ink · Cream · Light · Dark · Pastel · Champagne · Sky; Auto Glass, Auto Paper and Cream follow the light and dark setting of the Mac, the others never change; in Auto Paper, Paper and Ink a window is one flat page with thin lines in place of cards; on macOS 14 and 15 a blur takes the place of the glass, which comes with macOS 26; with Reduce Transparency on in macOS, every window is filled), launch at login, the daily update check (with **Check now**), and the permission list (Accessibility, Microphone, and Speech Recognition in Hands-Free). Each permission row opens the matching System Settings pane; the logo tab is badged whenever a grant is missing.
 
 Hover the **ⓘ** on any section, or next to one of the overlay's settings, for in-app help.
 
~~~~

## Phase 8. Four themes leave

**One commit, the last, so that it can be dropped,** by the lead: `git reset --hard HEAD~1` while it is the last one,
`git revert <its sha>` as soon as anything follows it. The owner leans to it and has not said yes.

**Files:** `Kit/OWTheme.swift`, `Kit/OverlayPresence.swift`, `OWThemeChecks.swift`, `TranscriptionOverlay.swift`, AGENTS.md, README.

- Before 8.1: `overlay lightglass` into `$R/7-overlay-lightglass`.
- **8.1** `take 8 | git apply -`, then the gate.
- **8.2** Draw `windows` with each old name stored and read the list's first line:
  `champagne` and `light` give `theme: paper`, `dark` gives `theme: ink`, `cream` gives `theme: autopaper`. And
  `scripts/screenshots.sh "$R/none" cream` ends with `there is no theme "cream"` before it builds.
- **8.3** `overlay lightglass` into `$R/8-overlay-lightglass`; `same` with the folder before names nothing but what
  0.4 named: the dark plate of LED Bars, Graph and Curtain has kept its colours under its new name.
- **8.4** `feat(theme): Light, Dark, Cream and Champagne leave`

**Differed:** the patch applied as written, and every step printed what it should. One comment in `OWTheme.swift` was
changed beyond it: `warn` is more orange than in Pastel and Sky, not than "in the solid themes", since Paper and Ink
have the `warn` of the glass themes. Beyond the steps: with an old name stored, every window picture is the same file
as in its successor, and the windows of the eight themes that stay, and their overlay in Light Glass, Dark Glass,
Auto Paper, Ink, Pastel and Sky, are the same files as before the phase.

~~~~diff phase-8
diff --git a/AGENTS.md b/AGENTS.md
index f7c1004..70aec02 100644
--- a/AGENTS.md
+++ b/AGENTS.md
@@ -260,11 +260,11 @@ Don't undo:
 - **Wave's height is never the user's.** Its two height limits are equal (`setHeightLimits`), so AppKit offers no resize at the top and bottom edges, and `windowWillResize` keeps the height in a drag of the side edges. Left free, a press near the top edge, where the grip is, stretched the window instead of moving it. `canHide = false`: Cmd+H in Settings must not take the overlay away for good.
 - **The overlay reads the recorder's state from its own mirror** (`recorderState`): in the Wave style only the wave and the pause bar observe the recorder.
 - **The wave's colour says what is happening: red is recording, green is reading aloud, gold is Hands-Free waiting for its start word** (the owner, 28 Dec 2026: "I was wondering if the wave lines can be green on speaking, red on recording, cleaner on what is happening"). Through 2.2.1 all three were gold. Transcribing and rest stay grey (`inkSoft`). Wave only: the bars of LED Bars, Graph and Curtain keep their colours. `OverlayWaveColour` (Kit) decides, the view only draws, and the badge beside the wave has the same colour (`OverlayBadge.colour(reading:)`).
-  - **Gold is left for listening:** no other state of the wave or the badge may have it. "Gold" is `accentDeep`, which is near-black in Light, near-white in Dark and blue in Pastel. The pause bar of Hands-Free, which counts the silence that ends a recording, is red like the wave above it, in every style (`OverlayWaveState.recording.colour`): it counts only while something is recorded. Through 2.2.1 it filled in gold.
+  - **Gold is left for listening:** no other state of the wave or the badge may have it. "Gold" is `accentDeep`, which is blue in Pastel. The pause bar of Hands-Free, which counts the silence that ends a recording, is red like the wave above it, in every style (`OverlayWaveState.recording.colour`): it counts only while something is recorded. Through 2.2.1 it filled in gold.
   - **A sign of the state outside the overlay** takes its colour from the same rule: `OverlayBadge.colour(recorder:reading:)`, drawn with `OWColor.token`. The state line in Settings → Dictation does (`DictationStatus`, Kit), and says the badge's word: "Listening…" in green while a reply is read in Hands-Free. What waits (Hands-Free off, the speech model loading or failed) is `warn` there: a dot has no symbol, and red alone would say that something is recorded.
   - **In Hands-Free the wave is green while a text is read aloud,** though the microphone is open for "hold on": the start word is refused then, so gold would say something untrue. The bars are still the microphone's, and the badge keeps its ear, in green.
-  - **Red is `recording`, green is `speaking`.** That is `live`, but a shade deeper in Light, Pastel, Champagne, Sky and Cream's light palette, where `live` reached only 2.62 to 2.90:1 on the casing with a black page behind it. `OWThemeChecks` holds both at 3:1 there in every theme, and holds `speaking` to `live`'s own hue, no deeper than it has to be. Don't deepen `live` for it: it is the tick and the dot in the windows.
-  - **Red and green can't be told apart by lightness:** only 1.09 to 1.54:1 lies between them, and with Reduce Motion the still wave has one shape for both. The badge's symbol tells them apart, so it stands beside the wave always (`overlayWaveFailures()`).
+  - **Red is `recording`, green is `speaking`.** That is `live`, but a shade deeper in Pastel and Sky, where `live` reached only 2.63 to 2.71:1 on the casing with a black page behind it. `OWThemeChecks` holds both at 3:1 there in every theme, and holds `speaking` to `live`'s own hue, no deeper than it has to be. Don't deepen `live` for it: it is the tick and the dot in the windows.
+  - **Red and green can't be told apart by lightness:** only 1.09 to 1.29:1 lies between them, and with Reduce Motion the still wave has one shape for both. The badge's symbol tells them apart, so it stands beside the wave always (`overlayWaveFailures()`).
   - On the themed face the bars fade to 0.55 at the old end, as the gold ones did. That end is not held at 3:1, the rest is.
 - **The wave answers fast, whatever the microphone's buffers** (2.2.1; owner: "a little faster, more responsive, they open very slowly"). Through 2.2.0 it got one bar per buffer. The app asks for 512 frames, and a tap does not honour that: `AVAudioNode.h` gives 100 to 400 ms as the supported range, and on the build Mac (26 Dec 2026, an engine in offline rendering, no device) a tap asked for 512 or 1,024 frames delivered 4,800 at 48 kHz, 4,410 at 44.1 kHz and 1,600 at 16 kHz, always 100 ms. At that size a sudden loud sound took 0.85 s to reach half height and 3.4 s to fill three quarters of the row; now 0.13 s and 0.6 s (calculated from the code, not seen; `waveOpening` in the Kit's checks). `WaveLevels` (Kit) holds it: one bar per 20 ms of sound, a rest carried into the next buffer, 0.7 of the way up and 0.45 down per bar (0.25 through 2.2.1, see "The lines go down faster"), the newest bar at half its height instead of a dot. **`blockSeconds` alone sets how fast the wave moves,** with one exception, the next point. The buffers of a live microphone are not measured: **read the line "Microphone: … frames per buffer …" in `paste_debug.log`** (one per opened microphone, at its 20th buffer) on a real Mac before tuning; it settles the size. Were it 512 frames there, the row would fill more slowly than in 2.2.0 (0.36 → 0.5 s), though each sound would show sooner.
   - **While Hands-Free only listens the row has bars of its own,** one per 100 ms of sound (`WaveLevels.listeningBlocks`, 5 blocks), and moves one bar a redraw, as in 2.2.0. With the 20 ms bars it jumped five (20 pt of a 130 pt row) at each of that state's ten redraws a second, for hours. The answer to a jump is longer bars, never more redraws. They are made as the sound comes in, not when they are drawn: regrouped at each redraw, a bar would change its height while it is shown. At "initiate" the row changes once to the 20 ms bars of the same sound. A buffer that comes just as the row is redrawn can still give one redraw no bar and the next one two.
@@ -311,7 +311,7 @@ Don't undo:
 
 ### Theming (2.0.1; glass in the windows, 2.2.1)
 
-Twelve themes live in pure `OWTheme` (`OpenWhispererKit`): **Auto Glass** (Light Glass or Dark Glass, as the Mac is set; the default from 2.3.0, owner, 28 Dec 2026: "yes please"), **Light Glass** (the default of 2.2.1), **Dark Glass**, **Auto Paper** (Paper or Ink, as the Mac is set), **Paper** and **Ink** (see "The themes of lines"), **Cream** (the original identity; it follows the Mac too) and the ports of the Authé design system's palettes, Light, Dark, Pastel, Champagne and Sky (`apps/authe-app/app/globals.css` — `:root`, `.dark`, `.pastel`, `.champ`, `.sky-champ`, defined in OKLCH and converted to sRGB). `ThemeManager` stores the choice in `ui_theme` whenever one is picked, the one in force included, sets each window's own appearance and ground (`ThemeManager.style`, which every window the app makes must go through; deliberately not `NSApp.appearance`, which drew a white block behind the menubar icon), and repaints its windows plus the overlay's face. The order of the cases is the order of the picker, and the default leads it. A copy with nothing stored moves to the new default; there is no migration, and none may be added: `ui_theme` is there only when somebody picked a theme, so a stored `lightglass` was chosen and is kept.
+Eight themes live in pure `OWTheme` (`OpenWhispererKit`): **Auto Glass** (Light Glass or Dark Glass, as the Mac is set; the default from 2.3.0, owner, 28 Dec 2026: "yes please"), **Light Glass** (the default of 2.2.1), **Dark Glass**, **Auto Paper** (Paper or Ink, as the Mac is set), **Paper** and **Ink** (see "The themes of lines") and two ports of the Authé design system's palettes, Pastel and Sky (`apps/authe-app/app/globals.css`: `.pastel`, `.sky-champ`, defined in OKLCH and converted to sRGB). Light, Dark, Cream and Champagne left on 31 Dec 2026: a copy that has one of them stored opens in its successor (`OWTheme.successors`: Paper, Ink, Auto Paper, Paper), and the file is only read differently, never rewritten. `ThemeManager` stores the choice in `ui_theme` whenever one is picked, the one in force included, sets each window's own appearance and ground (`ThemeManager.style`, which every window the app makes must go through; deliberately not `NSApp.appearance`, which drew a white block behind the menubar icon), and repaints its windows plus the overlay's face. The order of the cases is the order of the picker, and the default leads it. A copy with nothing stored moves to the new default; there is no migration, and none may be added: `ui_theme` is there only when somebody picked a theme, so a stored `lightglass` was chosen and is kept.
 
 **A window in a glass theme,** from the back to the front: the glass, a wash of the page colour (`OWSurfaces`), and on that the cards and plates that text stands on. The glass comes from `OWGlass`, the same for the overlay and the windows: the system's on macOS 26 and later, a blur before. `OWGlass.windowsUseSystemGlass = false` gives the windows the blur on every macOS and leaves the overlay alone: the first thing to try if a whole window of glass looks wrong. The backdrop (`OWBackdropView`, put behind the root view by `.owWindowBackdrop()`) draws glass, wash and a plate under the window's title, or the plain page colour in a solid theme; in a theme of lines the strip under the title too.
 
@@ -354,7 +354,7 @@ Don't undo:
 - **The details of the controls follow the theme, not the glass** (`ThemeManager.isGlassTheme`: card line and corner, slider track, list border and arrows, links; `drawsLines` likewise), so they stay with Reduce Transparency, whose users need to see them most. `surfaces.isGlass` is only for what is see-through.
 - **No glass on glass,** and popovers, menus and alerts stay the system's own, solid. An alert takes the windows' appearance (`ThemeManager.styleAlert`), or it opens white over Dark Glass on a light Mac.
 - **What stands in the glass has the look of its window, light or dark, whatever is behind the window** (`OWGlass.repaint`, 2.3.0). `NSGlassEffectView` puts its content in a private view and gives that an appearance of its own; its debug text says `adaptiveAppearance=on`, so it may choose light or dark by what is behind it. The tint is not in there, nor is the window's title. Auto Glass has a palette for each look, so on a light Mac, over a dark window, it would get a black title on a near-black plate in Settings, and dark plates on a light tint in the overlay (Light Glass and Dark Glass have one palette, only the strength of the wash would change). **That the glass does this behind a view as large as ours was not seen on a display;** its private view was switched by hand, in windows that are never shown, and the wrong look came out: in Auto Glass in the windows and in the overlay, in Light Glass and Dark Glass only as another strength of the wash in the windows. With the fix it no longer does. The glass was read on macOS 27.2 only.
-  - The content stands in a view that `OWGlass.system` makes, and that view has the window's appearance: a view's own wins over the glass's. Tint and appearance are set in one call. Nobody else gives a view a look. Not the content itself: taken out of the glass for a solid theme it would keep the old look, and in Cream the window's ground stayed light on a dark Mac (tried).
+  - The content stands in a view that `OWGlass.system` makes, and that view has the window's appearance: a view's own wins over the glass's. Tint and appearance are set in one call. Nobody else gives a view a look. Not the content itself: taken out of the glass for a solid theme it would keep the old look, and in Cream, a solid theme that followed the Mac, the window's ground stayed light on a dark one (tried).
   - A view with a look of its own does not hear that the Mac changed. So `OWBackdropView`, which stands outside the glass, repaints it for the windows, and the overlay watches its window's `effectiveAppearance` (`lookWatch`). Through 2.2.1 the overlay heard of it from its content; without the watch it now keeps the old look until a theme is picked (tried).
   - There is no public switch for it: the header offers `style`, `tintColor`, `cornerRadius` and `contentView` in the SDK of 26.5, and `effectIsInteractive` besides in that of 27.2. `_adaptiveAppearance` is private. `glassLookFailures()` and `overlayWindowFailures()` (HookTests) hold the lines and that no condition stands around them; that the content is pinned into the holder shows only in the pictures.
 - **Reduce Transparency makes every window solid, Increase Contrast every card and plate** (`OWSurfaces`), also while a window is open.
@@ -362,7 +362,7 @@ Don't undo:
 - **`ThemeManager`'s palettes are observed** (`ObservationRegistrar`, by hand: `@Observable` and `@Published` exclude each other), so every view that reads an `OWColor` is drawn again. Through 2.2.0 only the views a change reached from the root were: a card's header kept the old theme's colours until its tab was left.
 - **`OWColor`'s tokens are computed `var`s, never `let`.** A `static let` caches once per process, which would freeze the palette at launch. The same trap bit the wave's three gradients (`OverlayWave`) — they were `static let` and kept drawing the old theme's colours until relaunch.
 - **Anything derived from `OWColor` must be recomputed, not stored.** `CALayer` colours and the glass's tint resolve immediately and need an explicit repaint: `TranscriptionOverlay.refreshTheme()`, `OWGlass.repaint`. A page colour is read in the window's appearance (`OWGlass.page(in:)`): the light palette alone is wrong for Auto Glass on a dark Mac.
-- **Contrast is unit-tested.** `OWThemeChecks` holds every text pair to 4.5:1 in every theme; Cream's `accentDeep` is `0x836334` for it. In the glass themes the edge of a checkbox is held at 3:1 too, and in the themes of lines, where the strip with the tabs has pairs of its own.
+- **Contrast is unit-tested.** `OWThemeChecks` holds every text pair to 4.5:1 in every theme. In the glass themes the edge of a checkbox is held at 3:1 too, and in the themes of lines, where the strip with the tabs has pairs of its own.
 - **`--render-windows` and `--render-screenshots` work in an empty home folder of their own** (`SnapshotHome.enter`, before anything else, the only caller of `Paths.useStandIn`; removed at the end), with a recorder that never asks (`skipPermissionCheck`), no Accessibility watch, and a server and models that are only said to run (`ServerManager.stage`). A tab that opens is not passive: it asks for the microphone, stores what it has just read, and fetches a chosen voice's model. `pictureModeFailures()` (HookTests) holds each of these for both, that all three modes draw at two pixels per point, that `scripts/screenshots.sh` refuses the settings folder, that every Settings tab is in the screenshots, and that every titled window the app makes is drawn by `--render-windows`: a new window gets a `make()` that `show` uses too, and a scene.
 - **A link takes `.foregroundColor(OWColor.link)`.** The ink colour that `.owWindowBackdrop()` sets for labels without a colour reaches `.buttonStyle(.link)` too, and "Check now" looked like plain text (found in the pictures). It is the system's blue in the other solid themes, `accentDeep`, which the contrast checks cover, in a glass theme, and ink in a theme of lines, where a line under it says that it is a link.
 - **First-run setup's download strip keeps its height** (`.fixedSize` in `FirstRunView`), and the window grows with it. Through 2.2.0 several failures at once were drawn over the footer; the usual two download lines fitted.
diff --git a/README.md b/README.md
index 834b7a6..407ac0d 100644
--- a/README.md
+++ b/README.md
@@ -402,7 +402,7 @@ The light is also green while such a program has an open stream: a connection on
 
 **Advanced** — model status (Whisper STT / spoken replies), **Translate to English** (it swaps the speech model, so it lives with the model settings), the TTS server and port (connected agents follow a changed port), delete downloaded models, remove the old Kokoro and Supertonic-3 files (shown only while they are on disk), the events log, and Copy Diagnostics.
 
-**General** (the logo tab, on the right) — version and engine summary, first-run and model-loading progress, **Themes** (Auto Glass, the default · Light Glass · Dark Glass · Auto Paper · Paper · Ink · Cream · Light · Dark · Pastel · Champagne · Sky; Auto Glass, Auto Paper and Cream follow the light and dark setting of the Mac, the others never change; in Auto Paper, Paper and Ink a window is one flat page with thin lines in place of cards; on macOS 14 and 15 a blur takes the place of the glass, which comes with macOS 26; with Reduce Transparency on in macOS, every window is filled), launch at login, the daily update check (with **Check now**), and the permission list (Accessibility, Microphone, and Speech Recognition in Hands-Free). Each permission row opens the matching System Settings pane; the logo tab is badged whenever a grant is missing.
+**General** (the logo tab, on the right) — version and engine summary, first-run and model-loading progress, **Themes** (Auto Glass, the default · Light Glass · Dark Glass · Auto Paper · Paper · Ink · Pastel · Sky; Auto Glass and Auto Paper follow the light and dark setting of the Mac, the others never change; in Auto Paper, Paper and Ink a window is one flat page with thin lines in place of cards; on macOS 14 and 15 a blur takes the place of the glass, which comes with macOS 26; with Reduce Transparency on in macOS, every window is filled), launch at login, the daily update check (with **Check now**), and the permission list (Accessibility, Microphone, and Speech Recognition in Hands-Free). Each permission row opens the matching System Settings pane; the logo tab is badged whenever a grant is missing.
 
 Hover the **ⓘ** on any section, or next to one of the overlay's settings, for in-app help.
 
diff --git a/app/Sources/OpenWhisperer/TranscriptionOverlay.swift b/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
index 750b1ab..7f0ecef 100644
--- a/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
+++ b/app/Sources/OpenWhisperer/TranscriptionOverlay.swift
@@ -81,7 +81,7 @@ class TranscriptionOverlay: NSObject, NSWindowDelegate, ObservableObject {
     /// The system's glass (`NSGlassEffectView`, macOS 26 and later). Held as a plain view: the
     /// class does not exist before 26.
     private var glassView: NSView?
-    /// Tells when the window's look changes, on screen or not: Auto Glass, Auto Paper and Cream
+    /// Tells when the window's look changes, on screen or not: Auto Glass and Auto Paper
     /// follow the Mac. The window is asked and not the content, which in the glass keeps the look it was
     /// given last (`OWGlass.repaint`) and does not hear of the window's.
     private var lookWatch: NSKeyValueObservation?
@@ -1772,7 +1772,7 @@ struct WaveformBar: View {
 
     private var marqueeColor: Color {
         guard onDarkPlate else { return statusIsError ? OWColor.danger : OWColor.accent }
-        let dark = OWTheme.cream.palettes.dark
+        let dark = OWTheme.smokedPlate
         return statusIsError ? Color.ow(dark.recording, dark.recording) : Color.ow(dark.accent, dark.accent)
     }
 
diff --git a/app/Sources/OpenWhispererKit/OWTheme.swift b/app/Sources/OpenWhispererKit/OWTheme.swift
index eeed6ab..10f5259 100644
--- a/app/Sources/OpenWhispererKit/OWTheme.swift
+++ b/app/Sources/OpenWhispererKit/OWTheme.swift
@@ -62,11 +62,10 @@ public struct OWPalette: Sendable, Equatable {
 /// The order of the cases is the order of the picker, and the default leads it, as in the Mode
 /// pickers.
 ///
-/// **Cream** is the original Open Whisperer identity and follows the Mac's light and dark setting
-/// too, because that is how the app behaved before themes existed. The other five are ports of the
-/// Authé design system's palettes (`apps/authe-app/app/globals.css` — `:root`, `.dark`, `.pastel`,
-/// `.champ`, `.sky-champ`), whose OKLCH values were converted to sRGB. A fixed theme deliberately
-/// does *not* follow the Mac: picking "Dark" means dark, not "dark unless macOS says otherwise".
+/// **Pastel** and **Sky** are ports of the Authé design system's palettes
+/// (`apps/authe-app/app/globals.css`: `.pastel`, `.sky-champ`), whose OKLCH values were converted to
+/// sRGB. A fixed theme deliberately does *not* follow the Mac: picking "Ink" means dark, not "dark
+/// unless macOS says otherwise". Four older themes left on 31 Dec 2026 (`successors`).
 ///
 /// The raw values are what `ui_theme` holds. They are written out, in lowercase, because `parse`
 /// lowercases what it reads: the implicit "darkGlass" would never be found again, and picking Dark
@@ -78,11 +77,7 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     case autoPaper = "autopaper"
     case paper
     case ink
-    case cream
-    case light
-    case dark
     case pastel
-    case champagne
     case sky
 
     /// What a copy with no stored theme gets, so a copy that never chose one moves to it at the
@@ -98,11 +93,7 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         case .autoPaper: return "Auto Paper"
         case .paper: return "Paper"
         case .ink: return "Ink"
-        case .cream: return "Cream"
-        case .light: return "Light"
-        case .dark: return "Dark"
         case .pastel: return "Pastel"
-        case .champagne: return "Champagne"
         case .sky: return "Sky"
         }
     }
@@ -117,9 +108,9 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     /// `default:` stood here, and a new dark theme would silently have had light controls.
     public var appearance: Appearance {
         switch self {
-        case .autoGlass, .autoPaper, .cream: return .followsSystem
-        case .darkGlass, .ink, .dark: return .dark
-        case .lightGlass, .paper, .light, .pastel, .champagne, .sky: return .light
+        case .autoGlass, .autoPaper: return .followsSystem
+        case .darkGlass, .ink: return .dark
+        case .lightGlass, .paper, .pastel, .sky: return .light
         }
     }
 
@@ -127,7 +118,7 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     public var isGlass: Bool {
         switch self {
         case .lightGlass, .darkGlass, .autoGlass: return true
-        case .autoPaper, .paper, .ink, .cream, .light, .dark, .pastel, .champagne, .sky: return false
+        case .autoPaper, .paper, .ink, .pastel, .sky: return false
         }
     }
 
@@ -145,7 +136,7 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     public var structure: Structure {
         switch self {
         case .autoPaper, .paper, .ink: return .lines
-        case .autoGlass, .lightGlass, .darkGlass, .cream, .light, .dark, .pastel, .champagne, .sky: return .cards
+        case .autoGlass, .lightGlass, .darkGlass, .pastel, .sky: return .cards
         }
     }
 
@@ -169,16 +160,8 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
             return "Near-black text on flat paper, thin lines in place of cards. Stays light whatever your Mac is set to."
         case .ink:
             return "Warm white text on flat near-black, thin lines in place of cards. Stays dark whatever your Mac is set to."
-        case .cream:
-            return "The original warm cream and gold. Light or dark, as your Mac is set."
-        case .light:
-            return "Neutral greys on white. Stays light whatever your Mac is set to."
-        case .dark:
-            return "Neutral greys on near-black. Stays dark whatever your Mac is set to."
         case .pastel:
             return "Soft blue and rose. Stays fixed whatever your Mac is set to."
-        case .champagne:
-            return "Cream with champagne gold and a sky-blue tint. Stays fixed whatever your Mac is set to."
         case .sky:
             return "Soft sky blue with a champagne accent. Stays fixed whatever your Mac is set to."
         }
@@ -194,17 +177,23 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
     public static let explanation = "The colours of Settings, the app's other windows and the overlay. "
         + "In Light Glass, Dark Glass and Auto Glass, what is behind a window shows through it, and text stays on cards and plates of the theme's colour. "
         + "In Auto Paper, Paper and Ink a window is one flat page, with thin lines in place of cards. "
-        + "Auto Glass, Auto Paper and Cream follow your Mac's light and dark setting; every other theme never changes. "
+        + "Auto Glass and Auto Paper follow your Mac's light and dark setting; every other theme never changes. "
         + "With Reduce Transparency on in macOS, every window is filled."
 
     /// Parse a persisted value, falling back to the default for anything unrecognised so a
     /// hand-edited or stale pref can never leave the UI unstyled.
     public static func parse(_ raw: String?) -> OWTheme {
-        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
-              !trimmed.isEmpty, let theme = OWTheme(rawValue: trimmed) else { return .default }
-        return theme
+        let stored = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
+        return OWTheme(rawValue: stored) ?? successors[stored] ?? .default
     }
 
+    /// The four themes that left on 31 Dec 2026, and what a copy that has one of them stored opens in:
+    /// the theme nearest to it, which follows the Mac where the old one did. The file is only read
+    /// differently. It is written when somebody picks a theme, and by nothing else.
+    public static let successors: [String: OWTheme] = [
+        "light": .paper, "champagne": .paper, "dark": .ink, "cream": .autoPaper,
+    ]
+
     /// The palettes for this theme. They differ only when the theme follows the Mac — every other
     /// theme returns the same palette for both, so it holds its look regardless of the setting.
     public var palettes: (light: OWPalette, dark: OWPalette) {
@@ -215,11 +204,7 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         case .autoPaper: return (Self.paperPalette, Self.inkPalette)
         case .paper: return (Self.paperPalette, Self.paperPalette)
         case .ink: return (Self.inkPalette, Self.inkPalette)
-        case .cream: return (Self.creamLight, Self.creamDark)
-        case .light: return (Self.neutralLight, Self.neutralLight)
-        case .dark: return (Self.neutralDark, Self.neutralDark)
         case .pastel: return (Self.pastelPalette, Self.pastelPalette)
-        case .champagne: return (Self.champagnePalette, Self.champagnePalette)
         case .sky: return (Self.skyPalette, Self.skyPalette)
         }
     }
@@ -282,42 +267,16 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         pillFill: 0x181B20, pickerBg: 0x0F1114, pickerBorder: 0x3A3F48, checkboxBorder: 0x757B84,
         recording: 0xFF8B80, warn: 0xF7AE5A, live: 0x6FD08C)
 
-    /// Open Whisperer's own identity, unchanged from 1.x.
-    static let creamLight = OWPalette(
-        page: 0xFAF7F1, surface: 0xFFFFFF, line: 0xDCCFB8,
-        ink: 0x2A2520, inkSoft: 0x6A6157, inkFaint: 0x786F64,
-        // accentDeep darkened from the historic 0x98763F: it is link text ("Grant") on the white
-        // card, a button's text on its own tint, and "Speaking..." on the page, and all three
-        // need WCAG AA's 4.5:1. Same gold, a shade deeper.
-        accent: 0xC0A06A, accentDeep: 0x836334, onAccent: 0x2A2520,
-        pillFill: 0xEADFC8, pickerBg: 0xF3EBDD, pickerBorder: 0xE0D4BD, checkboxBorder: 0xCBBFA9,
-        recording: 0xCC3D33, warn: 0x8A6122, live: 0x5E8C4E, speaking: 0x548244)
-
-    static let creamDark = OWPalette(
+    /// What LED Bars, Graph and Curtain stand on where the overlay is glass, in every theme, and the
+    /// light ink of a name under them (`OverlayFace.ground`): their colours were made for this dark. No
+    /// theme of its own. It was the dark half of Cream, which left on 31 Dec 2026.
+    public static let smokedPlate = OWPalette(
         page: 0x1E1B16, surface: 0x2A2520, line: 0x3A332B,
         ink: 0xF3ECDF, inkSoft: 0xB6AC9C, inkFaint: 0x978B7C,
         accent: 0xCBA86A, accentDeep: 0xD8B677, onAccent: 0x211B12,
         pillFill: 0x342D24, pickerBg: 0x332C23, pickerBorder: 0x423A30, checkboxBorder: 0x4A4136,
         recording: 0xE2675A, warn: 0xE0B25C, live: 0x86C06A)
 
-    /// Authé `:root`. Zero-chroma greys; the page is nudged off pure white so the white cards
-    /// still read as raised rather than dissolving into the background. The two greys are close
-    /// because `inkFaint` can't be lighter and stay readable.
-    static let neutralLight = OWPalette(
-        page: 0xFAFAFA, surface: 0xFFFFFF, line: 0xE5E5E5,
-        ink: 0x0A0A0A, inkSoft: 0x6B6B6B, inkFaint: 0x737373,
-        accent: 0x0A0A0A, accentDeep: 0x262626, onAccent: 0xFAFAFA,
-        pillFill: 0xF0F0F0, pickerBg: 0xF5F5F5, pickerBorder: 0xE5E5E5, checkboxBorder: 0xD4D4D4,
-        recording: 0xCB4242, warn: 0x8A611A, live: 0x4F8A3D, speaking: 0x4C863A)
-
-    /// Authé `.dark`, with its chart-palette red/amber/green for status.
-    static let neutralDark = OWPalette(
-        page: 0x0A0A0A, surface: 0x171717, line: 0x2E2E2E,
-        ink: 0xFAFAFA, inkSoft: 0xA1A1A1, inkFaint: 0x818181,
-        accent: 0xFAFAFA, accentDeep: 0xE5E5E5, onAccent: 0x0A0A0A,
-        pillFill: 0x262626, pickerBg: 0x262626, pickerBorder: 0x3A3A3A, checkboxBorder: 0x454545,
-        recording: 0xE5604D, warn: 0xE0A54D, live: 0x3FB88A)
-
     /// Authé `.pastel`.
     static let pastelPalette = OWPalette(
         page: 0xEEF6FF, surface: 0xFFFAFC, line: 0xDFD2E2,
@@ -326,15 +285,6 @@ public enum OWTheme: String, CaseIterable, Sendable, Equatable {
         pillFill: 0xF3E3EA, pickerBg: 0xE7F0F8, pickerBorder: 0xDFD2E2, checkboxBorder: 0xCBBBD0,
         recording: 0xC04646, warn: 0x875E19, live: 0x4F8A6B, speaking: 0x478163)
 
-    /// Authé `.champ` — the brand's champagne gold over cream. Its translucent `rgba` tokens
-    /// are flattened here against the cream page, since these surfaces are opaque.
-    static let champagnePalette = OWPalette(
-        page: 0xFBF4EA, surface: 0xFFFFFF, line: 0xCDE6F5,
-        ink: 0x162330, inkSoft: 0x465865, inkFaint: 0x627182,
-        accent: 0xC29E6B, accentDeep: 0x806339, onAccent: 0x0B1017,
-        pillFill: 0xEDF3F5, pickerBg: 0xF2F6F8, pickerBorder: 0xCDE6F5, checkboxBorder: 0xB8D9EC,
-        recording: 0xBF4646, warn: 0x8A611A, live: 0x5E8C4E, speaking: 0x538043)
-
     /// Authé `.sky-champ` — sky blue leads and champagne accents, matching the source's
     /// `--primary` / `--accent` split. `accentDeep` carries the champagne (darkened from
     /// `#C29E6B` so it clears AA as link text on the white card surface); an earlier cut used a
diff --git a/app/Sources/OpenWhispererKit/OverlayPresence.swift b/app/Sources/OpenWhispererKit/OverlayPresence.swift
index 7409b9b..b083bd7 100644
--- a/app/Sources/OpenWhispererKit/OverlayPresence.swift
+++ b/app/Sources/OpenWhispererKit/OverlayPresence.swift
@@ -66,11 +66,9 @@ public enum OverlayFace: String, CaseIterable, Equatable {
 
     /// What LED Bars, Graph and Curtain stand on, in a light window and in a dark one: `page` is the
     /// ground, and `ink` is what a line of text takes there (`OWThemeChecks`: 4.5:1). On glass that is
-    /// their dark plate, in every theme. The filled face has the theme's own page, but Cream keeps its
-    /// historic smoked-dark instrument face in both appearances.
+    /// their dark plate, in every theme. The filled face has the theme's own page.
     public func ground(theme: OWTheme) -> (light: OWPalette, dark: OWPalette) {
-        let smoked = OWTheme.cream.palettes.dark
-        return self == .glass || theme == .cream ? (smoked, smoked) : theme.palettes
+        self == .glass ? (OWTheme.smokedPlate, OWTheme.smokedPlate) : theme.palettes
     }
 }
 
diff --git a/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift b/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift
index faf2aed..cdbca07 100644
--- a/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift
+++ b/app/Tests/OpenWhispererKitTests/OWThemeChecks.swift
@@ -11,12 +11,18 @@ func owThemeFailures() -> [String] {
             failures.append("OWTheme.parse round-trip failed for '\(theme.rawValue)'")
         }
     }
-    for raw in ["CREAM", " dark\n", "Sky"] where OWTheme.parse(raw) == .cream && raw != "CREAM" {
-        // case/whitespace normalisation should resolve these to a real theme
+    for (raw, theme) in [("INK", OWTheme.ink), (" paper\n", .paper), ("Sky", .sky), (" AutoPaper ", .autoPaper)]
+    where OWTheme.parse(raw) != theme {
         failures.append("OWTheme.parse did not normalise '\(raw)'")
     }
-    if OWTheme.parse("CREAM") != .cream { failures.append("OWTheme.parse: uppercase cream") }
-    if OWTheme.parse(" dark\n") != .dark { failures.append("OWTheme.parse: whitespace dark") }
+    // The four that left: read as the theme nearest to them, never as the default.
+    for (raw, theme) in [("light", OWTheme.paper), ("champagne", .paper), ("dark", .ink), ("cream", .autoPaper), (" Dark\n", .ink)]
+    where OWTheme.parse(raw) != theme {
+        failures.append("OWTheme.parse('\(raw)') must be \(theme.label), the successor of a theme that is gone")
+    }
+    for raw in OWTheme.successors.keys where OWTheme(rawValue: raw) != nil {
+        failures.append("OWTheme.successors names '\(raw)', which is a theme of the app")
+    }
     for raw in [nil, "", "   ", "nonsense", "solarized"] {
         if OWTheme.parse(raw) != .default {
             failures.append("OWTheme.parse(\(raw ?? "nil")) should fall back to the default")
@@ -54,8 +60,8 @@ func owThemeFailures() -> [String] {
             failures.append("OWTheme.\(theme.rawValue): must have a light page for light and a dark one for dark")
         }
     }
-    if OWTheme.allCases.filter({ $0.appearance == .followsSystem }) != [.autoGlass, .autoPaper, .cream] {
-        failures.append("Auto Glass, Auto Paper and Cream, and no other theme, follow the Mac's light and dark setting")
+    if OWTheme.allCases.filter({ $0.appearance == .followsSystem }) != [.autoGlass, .autoPaper] {
+        failures.append("Auto Glass and Auto Paper, and no other theme, follow the Mac's light and dark setting")
     }
     if OWTheme.autoGlass.palettes.light != OWTheme.lightGlass.palettes.light
         || OWTheme.autoGlass.palettes.dark != OWTheme.darkGlass.palettes.dark {
@@ -170,12 +176,15 @@ func owThemeFailures() -> [String] {
             for (name, p) in [("light", ground.light), ("dark", ground.dark)] {
                 let at = "LED Bars in \(theme.rawValue) [\(name)], \(face.rawValue)"
                 let isLight = relativeLuminance(p.page) > 0.55
-                if isLight, face == .glass || theme == .cream {
+                if isLight, face == .glass {
                     failures.append("\(at): the ground must be dark, the bars' colours were made for it")
                 }
-                if face == .themed, theme != .cream, p != (name == "light" ? theme.palettes.light : theme.palettes.dark) {
+                if face == .themed, p != (name == "light" ? theme.palettes.light : theme.palettes.dark) {
                     failures.append("\(at): the filled face must have the theme's own page")
                 }
+                // The bar that counts the pause stands under these bars too, on its own track.
+                let pause = contrastRatio(p[keyPath: OverlayWaveState.recording.colour], p.line)
+                if pause < 3 { failures.append("\(at): the pause bar on its track is \(String(format: "%.2f", pause)):1, below 3:1") }
                 let opacity = face == .glass ? OverlayFace.analyzerPlateOpacity : OverlayFace.filledOpacity(lightPage: isLight)
                 // Solid with Increase Contrast or Reduce Transparency.
                 for (behind, backdrop, drawn) in [("black", UInt32(0x000000), opacity), ("white", 0xFFFFFF, opacity), ("nothing", 0, 1)] {
~~~~

## After

- **9.1** The report: the commits, every place that differs from this plan, the pictures looked at, and that nothing was
  seen on a display.
- **9.2 The lead, not the builder,** makes the DMG for the laptop: from `app/`, `./build-dmg.sh`.
  - Without a name to sign with, so it is signed ad hoc: this Mac has no "OpenWhisperer Dev" certificate, and
    with that name the script would stop when it signs. The one certificate that is here, an "Apple Development" one,
    is the owner's to decide on. **After every such build Accessibility and the microphone have to be allowed again on
    the laptop,** in System Settings, Privacy & Security.
  - It needs the network once: jq and the Pocket program are in no cache here. The script checks both by sha256.
  - It is named `OpenWhisperer-2.3.0.dmg` like the released one, because the version is not bumped: it is a test build
    and never goes on a release page.
  - **Before it goes out,** two looks at what was made:
    ```bash
    B="$WT/app/.build/OpenWhisperer.app/Contents"; H="$(mktemp -d)"
    ls "$B"/Resources/*.ttf "$B/Resources/licenses"     # Fraunces, HankenGrotesk-wght, both licences; no Outfit
    CFFIXED_USER_HOME="$H" "$B/MacOS/OpenWhisperer" --render-windows "$R/9-dmg"; echo $?   # 66 pictures, 0
    ```
    The second ends with 1 when a font is not in the app. The home folder is empty, so the theme is Auto Glass.
  - A build from this Mac records the SDK 14.0, a release a newer one, and macOS 26 and later choose parts of an app's
    look by that: the titlebar and the system's own controls above all. **What looks wrong there is checked in a build
    from GitHub before it is changed.** (Since 0996388 `build-dmg.sh` writes the SDK that was used into the app. This
    first test build was made before that.)
- What to look at there first: the design, section 10.

## Unresolved questions

1. Light, Dark, Cream, Champagne: retire? Meanwhile: yes, last commit, can be dropped.
2. Pastel and Sky too? Meanwhile: they stay.
3. The name "Auto Paper"? Meanwhile: as it is.
4. Monospaced values in every theme, or Paper and Ink only? Meanwhile: every theme (`OWFont.valuesAreMono`).
5. Header symbols in ink, or gold? Meanwhile: ink (`OWSign`).
6. Agents symbol: in Apple's >| the tip touches the bar. Right, or with a gap? Answered by the lead on 31 Dec: with a gap,
   in every theme (S6 below).
7. Granted, connected, Overlay on: green, or grey as in the concept? Meanwhile: green.
8. The logo on Ink: the icon with its white tile, or the four bare diamonds? Answered by the owner on 31 Dec: the
   diamonds (S2 below).

## After the first test build (31 Dec 2026)

The test build was made from 3b466a9 and handed over for the owner's laptop. What follows came after it, on the same
branch, and is not in that build.

**The owner's words of that day:**

- "after the review and fixing, release as 2.3.1 - change the screenshots on README". So the version, the note and
  the release are his decision, and a later step.
- "yes, bare diamond without the surrounding background frame... good catch", told that the icon's white tile is
  the brightest thing in an Ink window and that the bare diamonds would come in Paper and Ink. That they come in every
  theme is the lead's reading of it.
- "in README, there is a lot of changelog, maybe keep the last 2 releases only?" Done by another builder, on the branch
  `paper-readme`: the notes are in `CHANGELOG.md`, none of them reworded, and the README keeps the two newest.
- He has still not said in so many words that Light, Dark, Cream and Champagne go (question 1).

**What was read.** Three readers went through the pictures (Settings; setup and the small windows; the themes of cards)
and four reviewers through the change (SwiftUI; the Kit and the checks; the app as it was; the documents). A referee
then held each of their 47 findings against the code: 45 confirmed, 2 that only a display can settle. None must be
mended, 12 should be, 35 could be.

**Taken,** by the lead's ids. S is Settings, P is setup and the small windows, O is the themes of cards, K is the review.
"Lines" means in the themes of lines only.

- **0996388**
  - K0: `build-dmg.sh` and `scripts/screenshots.sh` write into the app the SDK that built it. Through the first test
    build an app made on this Mac said 14.0, so macOS drew it with a lower titlebar, and the pictures too.
- **763179c**
  - K3: the README's list of themes says that Auto Paper is Paper in light and Ink in dark. The app's own sentence is in 89b8e88.
- **89b8e88**
  - S1 (lines): General's description has its 9 pt under the name and runs to the right edge.
  - S2 (every theme): the logo is the four bare diamonds. On the selected tab's fill they take the colour of its words.
  - S3 (lines): a mark stands on the name's line, in Agents, in setup's agents and in Advanced's two models.
  - S4 (lines): the spinner of "Preparing models…" stands on its title's line.
  - S5 (lines): the same 8 pt on both sides of a line inside Models.
  - S6 (every theme): the symbol of the agents has a gap between the > and the |. Question 6.
  - S7 (lines): "Grant Microphone Access" has the colour of what must be done, in the middle of its button.
  - S8 (lines): "How you talk" and "Sound" have an outline as their symbol, like the other headers.
  - S10 (lines): the play button beside the voice ends on the right edge, in Settings and in setup.
  - S11 (lines): the strip of tabs has 12 pt at its sides, so that the selected tab's line ends on the right edge.
  - S13 (lines): every small button is at least 26 pt high.
  - S14 and P2 (lines): the two permission rows stand nearer, each sentence in setup belongs to its row, and the
    pane's title has its 20 pt again.
  - P1 (every theme): after Connect in setup the answer is brought into view. Two new scenes of `--render-windows` show
    it, so it draws 35 pictures, or 70 for a theme that follows the Mac. Built otherwise since: N1 below.
  - P3 (lines): a second gap of 8 pt in the rows with a problem is gone, so the first of the three stays on one line.
  - P4 (lines): the instructions and the events log have one left edge, 16 pt.
  - P5 (lines): the first term in Custom Vocabulary no longer stands in the corner of its field.
  - P7 (lines): the gold button is as high as the one beside it, 26 pt.
  - P10 and P11 (lines): the two notes under Voice in setup have one grey; the round symbol of Record Voice & Text is ink.
  - O1: Light Glass and Dark Glass lost the sentence "What is behind a window shows around them.", which the help text
    says too. General shows again, as it opens, that Startup follows.
  - O2: the engines' names in General are monospaced in the themes of lines only.
  - O6 (every theme): the words under the four symbols stand on one line.
  - K2 (lines): a press on the symbol of Integrations opens the section too. It did not work as built here: V2 below.
- **21eb8c0**
  - K1 (every theme): the overlay no longer shows a dictated "->" as an arrow. And the part of K4 that is about the fonts.
- **21ccdf5**
  - K4: the checks of the values' widths, of the lines and of the themes hold what AGENTS.md says of them.
- **The commits of the documents, after it**
  - K5: AGENTS.md names the exceptions where it said "every", and says what the checks do not see. The design and this
    plan say what was built.

**Left, and why:**

- S9, an edge around the wide grey buttons in Ink (1.10:1 on the page): a display has to say it first. It is on the
  design's list for the laptop.
- S12, two sizes of grey help lines: as in 2.3.0, and a change moves every tab.
- P8 and P9, more room in setup's strip and footer, and a sentence nearer to Mode: taste, and the window would grow.
- O3 and O4, monospaced values that look thin on a card, and their long hyphen: question 4 comes first.
- O5, the arrow in "Settings → Voice": a change of the app's words. O7, the version and two symbols by a point or two:
  nobody will see it.
- Two texts of setup that take a line more in the themes of lines (the third is P3): shorter words are the owner's.
- A copy with Cream stored, the overlay's face "Theme colour" and LED Bars has its bars on Paper's light page when the Mac
  is set to light, where Cream had a dark one: by design (section 9). The release note names the ways round: the face Glass or, with Reduce Transparency on, the style Wave or the theme Ink.
- The README's `general.png` said v2.3.0 beside the new fonts until the version was raised; the pictures were drawn after it.

**The independent check.** Five readers who had built nothing of it read ec62eec: Settings; setup and the small windows;
the themes of cards; the Swift code and the checks; the documents. Three of them found that a window ordered in with
`alphaValue` 0 takes real mouse events on this Mac, so clicks could be tried from then on.

**Taken,** by the ids of that round:

- **cc4d920**, V1 (every theme): the second click of a double click on Connect, Reconnect or Disconnect does nothing.
  In setup the page moved for the answer, and that click connected another agent (21 of 36 in Light Glass, 6 of 36 in
  Paper; none now). In Settings it pressed Disconnect, which stands where Connect stood (36 of 36; none now). 2.3.0's own
  code did both too, tried in a copy, so the release note says it. It held for a pointer that stands still only: CR-2 below.
- **af7ff50**
  - V2 (lines): the symbol of Integrations opens the section. The negative margin of K2 stood inside the button's label,
    and a button takes no click outside of its own frame.
  - V4 (lines): a permission row takes clicks over 25 pt again, not 20, for the same reason.
- **af330b6** (lines)
  - V3: the mark of the last answer in Settings → Agents stands on the first line of its text.
  - V5: so does the spinner of the banner "Speech model failed to load" while the voice still downloads.
- **bab7055** (checks only)
  - V6: `ow_record_sdk` is tried with a `vtool` of the check's own, so that it does not depend on the runner's Xcode.
  - V7: the app's icon is found under its other name too. V8: a text in the system's font also behind other modifiers.
- **4c04d49**, the documents. The largest: the 14.0 is written by SwiftPM's build engine, not by the linker, and with full
  Xcode 27.2 too, so `ow_record_sdk` is for a release as well.
- **6f3fd65**: a check that a version has its note in both files, and that the README's two are the two on top of
  `CHANGELOG.md`, word for word.

The pictures of all eight themes and of the overlay in Light Glass, drawn after V1 to V8, are the same files as before.

**Left after that check, and why:**

- The picture of setup after Connect stages the answer only, above rows that say "Not detected". Staging it whole means
  connecting an agent inside a picture mode. AGENTS.md says so.
- Seen by the builder and not decided: a double click on Next in setup skips a pane, and on the third one it closes setup,
  because Done takes its place (2.3.0 has the same button). A permission row's hover is there, in the themes of lines,
  6 pt wider on each side than what takes a click. Two more that stood here are mended by N1 and N3 below: the mark of
  setup's own answer, and that no check held the guard of V1.

**The second check, of c3c430d,** by readers who had built nothing of it. Two findings were faults in the code:

- **CR-1:** in setup a click where the next agent's Connect had stood, any time after the first press, connected another
  agent or nothing. The page was scrolled to the answer, and the list was sorted again after every press.
- **CR-2:** the guard of V1 asked macOS for the click's count, which begins at 1 again when the pointer slips by more than
  1.5 pt. So such a double click disconnected again.

**Built for them:**

- **N1** (every theme): the answer stands in a strip of its own under the list, no code scrolls the page, and the agents
  are sorted once, when the pane comes. One thing more than decided: the strip keeps the height of the highest answer.
  Without it a lower answer after a higher one moved a list that stood at its end, in 18 of 138 second presses.
- **N2:** the guard goes by time and place: 0.2 s longer than a double click, and less than 10 pt from the last press.
- **N3:** `connectPressFailures()` (HookTests) holds both. 18 faults were put into the sources, and it reported each.
- Tried with clicks in windows that are never visible, in all eight themes, light and dark; the numbers are in AGENTS.md.
  Of the 350 pictures of the windows only the 20 of setup after Connect changed.

**Not taken in this round:**

- The same guard on **Next**: by time and place, a fast click through the panes would lose every second click. Open.
- The marks of the download strip's rows with a problem, which stand between two lines of text in the themes of lines. Later.

**The third check, of 93ff58b,** by three readers who had built nothing of it. No fault that stops the release. Mended:

- The note said "could move up the list" without saying when: now "In 2.3.0 …", and "The list keeps its order".
- On cards, after Codex's answer, 1 pt of the fourth row showed as specks above the strip. Now the strip's two texts stand 6 pt
  apart, as in the card before, and the list gets 252 pt.
- `connectPressFailures()` now reads what is inside the guard, and that the answer goes when the pane changes.

**Found and left.** The first three stand in AGENTS.md as known gaps. 2.3.0 has the first two as well (read, not run), and
it has no guard at all:

- [ ] Where macOS always shows scroll bars, setup's buttons move 17 pt to the left once, when the first answer comes.
  A fix was tried with clicks; its look under a real scroll bar was not seen. For a Mac with a mouse.
- [ ] In Settings → Agents, Reconnect on a Codex row that says its hook was repaired moves the rows below by 65 pt.
  A fix was tried with clicks; no picture stages that state.
- [ ] A slow third click, or a second click held long, gets through the guard.
- [ ] `--render-windows` now and then draws one view wrong on a busy Mac and ends without an error (3 of about 3,500).
- [ ] With scroll bars always shown, the Settings tabs that scroll stand 8.5 pt further left than the others
  (read from pictures of Paper drawn with `-AppleShowScrollBars Always`, where the picture mode reports it as cut off).
- [ ] In a theme of lines nothing hints at the fourth agent once an agent is connected.

**Where it stands:**

- [x] The pictures and the change read, and the findings held against the code
- [x] The findings mended: five commits, the gate green at 21ccdf5
- [x] The windows drawn again in all eight themes and the overlay in four (Auto Paper, Light Glass, Dark Glass, Pastel), each with exit 0
- [x] AGENTS.md, the design, this plan and the README outside "What's New" say what is built
- [x] The mended places read once more by somebody who did not build them (ec62eec, five readers)
- [x] What they found mended: V1 to V8 and the documents
- [x] V1 to V8, the note and the documents of the release read by somebody who did not make them (c3c430d)
- [x] What they found mended: N1 to N3, the note and the documents
- [x] N1 to N3 read by somebody who did not make them (93ff58b, three readers: clicks, pictures, documents)
- [x] What they found mended: the note's words, the specks above the strip, a check that looks into the guard
- [x] The two commits of `paper-readme` brought over (29c84ed, ec62eec)
- [x] The version, 2.3.1, in both keys of `Info.plist` (2e14b4d)
- [x] The release note, in the README and in `CHANGELOG.md`: also what a stored Light, Dark, Cream or Champagne opens in, and the way round for LED Bars (2e14b4d)
- [x] The README's seven pictures drawn again, with `scripts/screenshots.sh`, and two new ones, General in Paper and in Ink (757beab)
- [x] The pull request, its checks, the merge (#68, squashed into main as 27e9f98; GitHub's check green on 4278028)
- [x] The tag, the DMG from GitHub's build, looked at before it is published (its version, the SDK it records, the fonts and licences in it), and the release page
- [x] The website: the entry in its changelog, the links to the DMG, its copies of the pictures
- [ ] The owner's laptop: what to look at first is the design, section 10

## 2.3.1 is out (31 Dec 2026)

Published as Latest at 20:44 CET: tag `v2.3.1` on 27e9f98, `OpenWhisperer-2.3.1.dmg` from GitHub's own build
(sha256 `4a9898ca48d69ac75994fe4bba4c7edd903138c1953f9a588b909dfb99781aa6`, 20,204,607 bytes). The release page opens
with the note that the app is not notarized, then says that 2.3.1 was built on a Mac without a display.

**Checked on the DMG before it was published,** in a copy of its app and in throwaway home folders:

- Version 2.3.1 in both keys. The program records the SDK 26.2, so macOS draws a release's titlebar. arm64, the seal
  valid, signed ad hoc.
- Inside: Hanken Grotesk and Fraunces with their licences, no Outfit, the notices as in the repo, the speech program
  with a valid seal. The hooks and Pi's extension are the repo's files, unchanged since 2.1.2.
- Its own picture modes: the windows in Auto Glass (70), Auto Paper (70) and Light Glass (35), the overlay in Auto
  Glass and Auto Paper (94 each), each with exit 0 and no fault. The 140 window pictures of the two themes that follow
  the Mac and the 94 overlay pictures of Auto Paper are byte for byte the ones drawn from the local build of the same
  tree, which were looked at in all eight themes.
- The public download has the same sha256.

**After the last read of 93ff58b..7279afe** (two readers, no fault that stops the release): the note says "only" and
"or" under Known and gives both sides of the titlebar; AGENTS.md quotes the scroll bar fix as it was tried and says what
shows of the fourth row over a refusal too; the check holds the order inside the guard (fd1e3cd, 4278028).

The website has 2.3.1 since the same evening (its commits ac3528b and b561ee0). The worktree and the branch are gone.
**Nothing of 2.3.1 was seen on a display** when it went out: the open boxes above and section 10 of the design are
what waits for one.
