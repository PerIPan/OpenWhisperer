<p align="center">
  <img src="icon.png" width="128" alt="Open Whisperer icon">
</p>

# Open Whisperer

Full interactive Voice mode for [Claude Code](https://claude.ai/claude-code), [Codex CLI](https://github.com/openai/codex), Antigravity, and Pi on Apple Silicon. Talk to your AI, hear it talk back — all running locally on your Mac. Three voice input modes, voice personas, Auto-Focus & easy setup. Open Source.

<p align="center">
  <img src="docs/screenshots/dictation.png" width="45%" alt="Settings, Dictation tab in Light Glass: mode, trigger key, overlay style and face, language, custom vocabulary and App Focus">
  <img src="docs/screenshots/voice.png" width="45%" alt="Settings, Voice tab: voice and volume, the length of spoken replies and when they are spoken">
</p>
<p align="center">
  <img src="docs/screenshots/agents.png" width="45%" alt="Settings, Agents tab: Claude Code and Antigravity connected, Codex CLI and Pi with a Connect button, the persona, and Integrations closed">
  <img src="docs/screenshots/integrations.png" width="45%" alt="Settings, Agents tab at its end: Integrations open, hcGUI connected, with the link to its GitHub page">
</p>
<p align="center">
  <img src="docs/screenshots/advanced.png" width="45%" alt="Settings, Advanced tab: the state of the models, Translate to English, the server and its port, the events log and diagnostics">
  <img src="docs/screenshots/general.png" width="45%" alt="Settings, General tab: version, the speech engines, permissions and the theme, Light Glass">
</p>
<p align="center">
  <img src="docs/screenshots/overlay.png" width="312" alt="The overlay in Light Glass during a dictation: the badge, the wave and the dictated text">
</p>
<p align="center"><sub>Settings and the overlay in Light Glass, drawn by the app itself with <code>scripts/screenshots.sh</code>, not taken from a display: the backdrop and the blur of the glass are stand-ins drawn by code. The default theme is Auto Glass: Light Glass or Dark Glass, as the Mac is set.</sub></p>

## What It Does

You use your coding agent — **Claude Code, Codex, Antigravity, or Pi** — normally. After a turn you dictated by voice, the AI's reply is automatically spoken aloud through your Mac's speakers using a local TTS model. In Pi that holds for a prompt sent when Pi has finished: Open Whisperer does not see one that is sent while Pi works. Pick an English voice and the reply is written in a persona to match its accent (five of the six: Alba's accent is not documented, so Alba gets none); pick Jane in Spanish, Italian, Portuguese, Dutch, German or French and it's written in that language instead (you can also set replies to always speak — see Response mode). Three voice input modes: **Hold-to-Talk (default)** (hold hotkey to record, release to transcribe), **Press-to-Talk** (press hotkey to start/stop), or **Hands-Free** (say "initiate" to start recording, 3s silence auto-transcribes, say "hold on" to interrupt TTS).

Everything runs on your Mac — no cloud APIs; nothing you say or type leaves your machine. The only network traffic is the one-time model downloads and, unless you turn it off, a once-a-day check of GitHub for a newer version number.

## What's New

### 2.3.1

Three themes drawn with lines in place of cards, a new font in every theme, a logo without its white tile, and a new symbol for the agents.

**Paper and Ink**
- **Three new themes: Auto Paper, Paper and Ink.** A window in them is one flat page: thin lines between the groups of settings in place of cards, and a line under the selected tab. In Settings and first-run setup the symbols of headings and states stand in the left margin, and the rows begin on one edge beside them. Paper is near-black text on light paper and stays light. Ink is warm white text on near-black and stays dark. Auto Paper is Paper on a Mac set to light and Ink on a Mac set to dark. The windows are filled: nothing behind them shows through.
- **Light, Dark, Cream and Champagne are gone.** A copy set to Light or Champagne opens in Paper, one set to Dark in Ink, and one set to Cream in Auto Paper, which follows the Mac as Cream did. Auto Glass is still the default, and Light Glass, Dark Glass, Pastel and Sky stay.

**In every theme**
- **Text is set in Hanken Grotesk,** in the windows and in the overlay. It was Outfit. The headings in Settings stay in Fraunces.
- **What was chosen or measured is monospaced:** the choice a closed list shows, an app's name typed for App Focus, the volume, the port, the version and the number of vocabulary terms. In Auto Paper, Paper and Ink the names of the two engines in Settings → General too.
- **The logo in Settings is the four diamonds alone,** without the white tile around them. On the coloured ground of the selected tab they take its text colour. The app's icon is unchanged.
- **The Agents tab has a new symbol,** a > before a line, in place of the wand.

**Connecting an agent**
- **In first-run setup, the answer to Connect stays in view,** in a strip under the list of agents. What to do next stood below the part of the page that shows: for Codex, that the hook has to be approved once. The list keeps its order. In 2.3.0 an agent that was not found on the Mac could move up the list when it was connected.
- **A double click on Connect or Disconnect presses that button only.** In Settings → Agents the second click could press the other one, which had taken its place: a new connection was removed again, a removed one came back. In first-run setup it could connect another agent.

**Building from source**
- **An app built with `build-dmg.sh` has the titlebar of a release.** The script writes into the app which macOS SDK it was built with. With Swift 6.4.2 the app said 14.0 there, and macOS 27.2 drew its titlebars 28 points high, not 32, with the title in the middle, not on the left.

**Known:** a copy that was set to Cream now draws the styles LED Bars, Graph and Curtain on Paper's light page on a Mac set to light, where they stood on a dark one. That is so only with **Overlay face** set to **Theme colour**, or with Reduce Transparency on in macOS. In LED Bars and Curtain, yellow and green are faint there. The way round is **Glass** in Settings → Dictation → **Overlay face**; with Reduce Transparency on, it is the style **Wave** or the theme **Ink**.

**After the update:** a copy whose theme was never picked opens in Auto Glass, as in 2.3.0, and a picked theme that is still there is kept. Accessibility and Microphone have to be allowed again, as after every update ([how](#first-launch-on-a-new-mac)). The agents' hooks and Pi's extension are unchanged since 2.1.2: nothing to approve or reload. After an update from 2.1.1 or older, run `/reload` in Pi.

### 2.3.0

Who speaks in the overlay, a red and green wave, Auto Glass by default, and dictation that goes on while the translation model downloads.

**Overlay**
- **Who speaks is named under the wave,** "atlas speaks" for example, while a text is read aloud; in the LED Bars style under the bars. The other two styles show no name. The program that sent the text gives it, as hcGUI does since its release 1.4.0; the agents connected in Settings → Agents give none.
- **In the Wave style, the wave is red while recording and green while a reply is read aloud,** and so is the badge beside it. The wave had one colour for both, and keeps it while Hands-Free waits for "initiate".
- **The lines fall faster.** Calculated for a microphone that delivers its sound ten times a second: the wave's newest line is down to a tenth of its height in 0.2 seconds (0.3 before), a mark above the LED bars, and the line over the Graph style, in 0.7 seconds (1.2 before).
- **The wave ends 0.1 seconds after the voice,** and so does "Speaking". Both ran on over about half a second of silence.

**Glass**
- **Auto Glass is the default theme** and the first in the list: Light Glass on a Mac set to light, Dark Glass on a Mac set to dark. The default was Light Glass.
- **Glass windows are a little more see-through.** The theme's colour over the glass went from 46% to 36% in light windows, from 58% to 48% in dark ones. The cards under the text are unchanged.

**Menu and Settings**
- **The menu's first line says what still loads,** "Downloading the speech model… 42% of about 1.5 GB" for example. The menu did not say what its hourglass waited for, and Settings → Dictation said "Ready".
- **The percentage of a speech model's download counts bytes.** It counted files, a small one as much as the largest.
- **Hands-Free without a working microphone shows in the menu bar,** as a triangle and a menu item. Only the overlay and Settings → Dictation said it.
- **The speaker icon no longer shows with the voice server stopped,** nor with **Speak** set to **Only when I'm needed**.
- **⌘W closes the app's window in front, and ⌘, opens Settings from it.** ⌘W did nothing, and ⌘, needed the menu open.
- **Settings… keeps the tab of an open window,** unless something needs attention. It went back to Dictation each time.
- **The menu bar icon has a name for VoiceOver,** "Open Whisperer, loading" for example. It had only the symbol's, such as "Duration".

**Dictation**
- **A microphone allowed in System Settings is used from the next press on,** and a press without that permission says so in the overlay, in Hold-to-Talk once the key is held for half a second. Before, nothing was recorded until a window of the app came to the front, and the overlay said nothing.
- **In Hands-Free without the Accessibility permission, the overlay says "Not typed" and where the text is.** Before, the text counted as typed and nothing was said. The trigger key does nothing without that permission, as before.
- **With Settings in front and the last app quit, a dictation is no longer typed into Settings.** The overlay says "Not typed: no app to type into." Before, the text went there, and with Auto-Submit or Hands-Free Return after it.
- **A text typed key by key, as in terminals, no longer goes into Open Whisperer's own open menu.** The app waits up to 1 second for the menu to close, then says "Not typed: a menu or a window of Open Whisperer was in use." A menu opened in the middle of the text stops it at once: "Typed only in part: a menu or a window of Open Whisperer was in use." Before, letters could select an item there and Return pick it, Quit included. Found by reading the code, not seen happening.
- **A Ctrl, Option or Command key held while a text is typed key by key no longer changes it.** With Ctrl as the trigger key, pressed again while the last text was still typed, the rest went out as Ctrl with each key, and counted as typed.
- **A new press while the last text is still typed now says so too:** "Not recording: the last dictation was not finished yet." The app took its own typing for another key: the line did not show in Hold-to-Talk, and a tap in Press-to-Talk did nothing.
- **Switching away from Hands-Free during a recording says that the words are lost.** It said so only while the text was transcribed.
- **From an audio input with three or more channels, the first channel is recorded.** Before, such a recording was silent and ended in "Nothing heard." Tried with made-up sound, not with such a device. A microphone on another channel is still not heard.
- **The overlay's sentences show in its Wave style,** as before. The other three styles show "ERROR", and the sentence is in Settings → Dictation.

**Translate to English**
- **Dictation goes on while the translation model downloads** (about 948 MB): typed as spoken, not translated, and the overlay says so. Before, it waited for the download and the preparation. The preparation, a few minutes the first time, still holds it up.
- **Switched off during the download, it stops at the next 10 MB** of a large file, and what has arrived is kept for the next download. On a slow line that can take minutes. Before, dictation came back only when download and preparation were over.
- **A failed download leaves the normal model working.** The overlay says why, and **Retry** is in Settings → Advanced. Before, no speech model was loaded.
- **A download that broke off on a file's last byte can go on.** Before, every later try failed until the downloaded models were deleted in Settings → Advanced.

**For other programs on the same Mac**
- **`GET /v1/events`** stays open and sends the state as one line, at once and again when a dictation, a spoken text or Mute Spoken Replies changes it. It needs the header `X-OpenWhisperer-Events: 1` (see [The stream of changes](#the-stream-of-changes)).
- **`GET /v1/state` also tells of the newest dictation:** when its text was ready to be typed, whether Return is planned after it, and whether all of it was handed to the other app. The words are not in it.
- **`POST /v1/audio/play` takes the name of who speaks,** as `from`; a longer one is cut to 32 characters, the last of them "…". Shown in the overlay; never spoken, stored or logged.
- **Web browsers are refused on GET too,** tried with Chromium, Firefox and the WebKit of macOS, not with Safari. A page opened from the server's own address could read `GET /v1/state`. Of the addresses in brackets only `[::1]` is answered: a program that calls `http://[::]:8000` now gets 403.
- **A `POST /mcp` with the id `-1e309` no longer ends the app** and the dictation under way. It is answered with "Internal error".

**Known, not changed:** found by reading the code, not seen happening, and older than this release. When Spotlight, a launcher or another app's open menu has the keyboard just as a dictation is typed key by key, the text and Return can go there, and nothing is said. After a text put in through Accessibility, Return alone can go there. Without **App Focus**, a dictation into an app without a Dock icon goes to the last app that has one; App Focus set to that app is the way round. Up to 0.1 seconds of sound before the key is released can be missing from the recording. Hands-Free switched on while a reply plays over the speakers can take the reply for the room's noise and cut a dictation off; switching the mode off and on again while no reply plays is the way round.

**After the update:** a copy whose theme was never picked opens in Auto Glass: dark on a Mac set to dark, where 2.0.1 to 2.2.1 opened light; on a Mac set to light it stays light. A theme picked in Settings → General → Themes is kept, Light Glass too. Accessibility and Microphone have to be allowed again, as after every update ([how](#first-launch-on-a-new-mac)). The agents' hooks and Pi's extension are unchanged since 2.1.2: nothing to approve or reload. After an update from 2.1.1 or older, run `/reload` in Pi.

**Earlier releases:** the notes back to 1.5.0, but for 1.10.0, 1.10.1 and 1.11.0, are in [CHANGELOG.md](CHANGELOG.md); the notes and the download of every release are on the [releases page on GitHub](https://github.com/PerIPan/OpenWhisperer/releases).

## Install

[**Download OpenWhisperer-2.3.1.dmg**](https://github.com/PerIPan/OpenWhisperer/releases/download/v2.3.1/OpenWhisperer-2.3.1.dmg) — drag to Applications and launch. Or build it yourself: see [Building from Source](#building-from-source).

### First launch on a new Mac

OpenWhisperer isn't signed with a paid Apple Developer ID, so macOS blocks the first launch. Do one of these, once:

- **macOS 15 (Sequoia) and later:** open the app and dismiss the *"Apple could not verify…"* warning. Then open **System Settings → Privacy & Security**, scroll to *"OpenWhisperer was blocked"*, and click **Open Anyway**. (Right-click → Open no longer gets past this on macOS 15.)
- **Any macOS, from Terminal:** clear the download's quarantine flag before you open the DMG:
  ```bash
  xattr -d com.apple.quarantine ~/Downloads/OpenWhisperer-2.3.1.dmg
  ```
  If you already copied the app to Applications: `xattr -cr /Applications/OpenWhisperer.app`

Then allow **Accessibility** (to type into other apps) and **Microphone** when asked. **Settings → General** lists both and opens the right System Settings pane.

**After every update, grant both again.** macOS ties those permissions to the exact build, and without a Developer ID every release is a new build to macOS, so the new version starts without them. In **System Settings → Privacy & Security → Accessibility**, select OpenWhisperer, remove it with **−**, then add it back with **+**. For **Microphone**, answer the new prompt, or switch OpenWhisperer off and on under **System Settings → Privacy & Security → Microphone**. If neither works, run `tccutil reset Microphone com.openwhisperer.app` in Terminal and open the app again. Until then dictation does nothing and the menu bar shows a warning triangle.

On first launch, the app:
- Downloads the Whisper speech-to-text model, and Pocket TTS's English model (~219 MB) in the background
- Loads Whisper on the Apple Neural Engine (on an M6, and on an M1, M2 or M3 with macOS 27, its larger part runs on the graphics processor); Pocket TTS runs on the CPU, one sentence at a time. Replies are spoken once its model has downloaded
- Starts the in-app TTS server automatically (loopback only, port 8000)

While that one-time download and preparation runs, a four-step setup window opens (Permissions, Dictate, Voice, Agent). Its bottom line shows the progress of both models, and says what went wrong, with **Try Again**. Settings → General shows the same, plus the voice model's download in MB. If the voice model can't be downloaded or checked, General says replies are not spoken, and why, with **Try Again**. The menu bar icon shows an hourglass until both are ready.

Opening the app again while it runs (Finder, Spotlight, Launchpad) opens **Settings**: the way in when macOS has hidden the menu bar icon (see [Troubleshooting](#troubleshooting)).

A click on the icon in the menu bar opens a menu. From top to bottom:
- What still loads, only while something does: "Downloading the speech model… 42% of about 1.5 GB", for example
- **Update Available**, with the version, only when a newer release is out
- What needs attention, only when something does. A click opens the Settings tab with the way out
- **Settings…**
- **Show Overlay**. With **Show only while active** on, it reads **Show Overlay While Active**
- **Recent Dictations**: the last 10. A click copies one. Never saved to disk
- **Record Voice & Text** (not built yet)
- **Translate to English**
- **Mute Spoken Replies**
- **Setup…**: the four-step setup window again
- **Quit Open Whisperer**, at once and without a question. A dictation that is not typed yet is lost

The icon shows one state at a time. The first of these that is true:
- **Warning triangle**: something needs attention: a model that failed, a voice server that could not start or stopped by itself, Hands-Free that can't listen, or a missing permission, which shows only once nothing loads. The menu says which
- **Hourglass**: a model or the voice server still loads. The menu says which
- **Slashed speaker**: spoken replies are muted. Hidden by a triangle or an hourglass
- **Speaker**: the reply to the last dictation can be spoken. Shown only after a dictation into a terminal, an editor or the App Focus app, until the agent has the prompt, and for 90 seconds at most. Not shown while the voice server is stopped, nor with **Speak** set to **Only when I'm needed**
- **Waveform**: none of these

Everything else lives in the **Settings** window, across five tabs. **⌘,** opens it, only while the menu is open or one of the app's windows is in front. **⌘W** closes that window.

**Dictation**
- **Mode** — Hold-to-Talk (default), Press-to-Talk, or Hands-Free, with the trigger key (Ctrl, fn, Option, Cmd)
- **Overlay** — off, or pick a style: Wave (default), LED Bars, Graph, Curtain. At rest it is a badge and a wave, 180 × 44 points. With Wave, both are red while recording and green while a text is read aloud; while Hands-Free waits for its start word they have the theme's accent colour, gold in Light Glass, Dark Glass, Paper and Ink. The text of a dictation is shown in full, wrapped; the overlay grows for it, up to half the screen, then the text scrolls: upward at the bottom of the screen, downward at the top. A drag anywhere on it moves it, and its place is kept. A click on a dictation copies it; a click on the overlay never takes the keyboard from the app in front. With Wave, only its width is set by dragging an edge
- **Who speaks is shown in the overlay.** While a text is read aloud, a line under the wave names its speaker, "atlas speaks" for example, and the overlay is one line higher. With LED Bars the line is under the bars, which keep their height. Shown only when the program that sent the text gives a name. hcGUI gives one since its release 1.4.0; the agents connected in Settings → Agents give none. With Wave and LED Bars only: Graph and Curtain show no name
- **Dictations kept in view** — none (default), or the last one, two or three, under the wave. With none, a dictation's text stays 8 to 20 seconds. The grip that appears at the overlay's top edge sets the same
- **Overlay face** — **Glass** (default) shows what is behind the overlay; text and wave sit on plates of the theme's colour. **Theme colour** fills the whole overlay, as before 2.2.0. With Reduce Transparency on in macOS, the overlay is always filled
- **Show only while active** — hidden at rest; shown while recording, transcribing and reading aloud, for messages, and for 3 seconds when it is switched on
- **Language** — **all 100 languages Whisper supports**, searchable, and grouped by how well the model actually does: **Good accuracy** (56 languages at 35% word errors or fewer), **Limited accuracy** (9, each labelled with its own rate), and **Untested** (35 with no published benchmark). Nothing is hidden — whether a marginal language is usable depends on what you're dictating, so the app tells you what to expect instead of deciding for you. Rates come from OpenAI's published large-v3 benchmarks. **English is the default**; Auto-detect is still there as an explicit choice, but pinning a language avoids hallucinated text during silence and is measurably more accurate on short phrases
- **Custom vocabulary** — a glossary of your own terms, edited in its own window; misheard names are corrected to it, and real words are left alone
- **Translate to English** — not here: it swaps the speech model, so it lives in **Settings → Advanced**, and in the menu bar for quick access mid-conversation. Speak any language, get English text. One-time ~948 MB download, asked for before it starts; while it's on the spoken language is auto-detected and dictation is roughly twice as slow
- **App Focus** — switch to a target app before typing, press Return afterwards, and hand focus back

**Voice**
- **Voice** — **12 voices in 7 languages**, all on Pocket TTS, searchable: **Heart** (the default) and five more English voices — Jane, Eve, Vera, Alba and Michael — plus **Jane in Spanish, Italian, Portuguese, Dutch, German and French**. Rows show the language, the speaker, and whether it still needs downloading; **▶ previews any voice reading a sample in its own language**. Non-default voices download on demand: an English voice ~6–7 MB, another language ~227 MB with its voice. No other language has a voice: a sentence written in one is not spoken
- **Volume**
- **Length** — how much is spoken: Terse, Normal (default), Rich, or **Full** (a spoken paragraph that explains the reasoning, not just the outcome)
- **Speak** — Only when I dictate (default), On every turn, or **Only when I'm needed** (silent unless the turn ends on you)

**Agents** — all four agents (Claude Code, Codex CLI, Pi, Antigravity) with their own status and **Connect** and **Disconnect** buttons; connect as many as you use. Connected means that both the hook and the `speak` tool are in place; otherwise the row names what is missing. Only each agent's standard folder is used: a Claude Code or Codex folder set with `CLAUDE_CONFIG_DIR` or `CODEX_HOME` has to be edited by hand. Each has an ⓘ explaining exactly which files get written.

The tab ends with **Integrations**: programs on the same Mac that use Open Whisperer's local server. Today that is [hcGUI](https://github.com/PerIPan/herdr-core-GUI), a sidebar and a tab bar for herdr-core terminals and coding agents, in one Ghostty window. With its voice on, one line of Claude Code's or Pi's answer to a dictated prompt is spoken by Open Whisperer; a voice can be chosen for each agent. Pi's answers need hcGUI 1.4.1 or newer and its extension in Pi. A Claude Code or a Pi on the same Mac that is connected above is read aloud by Open Whisperer itself, in the voice of Settings → Voice, not by hcGUI. Disconnect leaves it to hcGUI, which then needs its own two hooks on the same Mac, or for a Pi its own extension. Those also let hcGUI read a connected one aloud: on request, when a dictated prompt was sent while Pi worked (Open Whisperer does not see such a prompt), and when a dictated prompt was not sent exactly as dictated. After a changed prompt both can speak, unless **Speak** is set to Only when I dictate, Auto-Submit is on, or the mode is Hands-Free. After **Disconnect** a Pi that already runs keeps Open Whisperer's extension until `/reload` or its next start. A green light means that it called in the 10 seconds before the tab was opened or **Check again** was pressed; the light does not change by itself. A click on the title opens the section; it opens by itself when hcGUI called in those 10 seconds. There is nothing to connect, and nothing is written into its files. hcGUI calls about once a second while its voice is on. Its releases up to 1.3.0 have no voice. With those the light stays off: the voice comes with hcGUI 1.4.0.

The light is also green while such a program has an open stream: a connection on which it is told each change, and which it opens once instead of calling again and again (see [The stream of changes](#the-stream-of-changes)).

**Advanced** — model status (Whisper STT / spoken replies), **Translate to English** (it swaps the speech model, so it lives with the model settings), the TTS server and port (connected agents follow a changed port), delete downloaded models, remove the old Kokoro and Supertonic-3 files (shown only while they are on disk), the events log, and Copy Diagnostics.

**General** (the logo tab, on the right) — version and engine summary, first-run and model-loading progress, **Themes** (Auto Glass, the default · Light Glass · Dark Glass · Auto Paper (Paper in light, Ink in dark) · Paper · Ink · Pastel · Sky; Auto Glass and Auto Paper follow the light and dark setting of the Mac, the others never change; in Auto Paper, Paper and Ink a window is one flat page with thin lines in place of cards; on macOS 14 and 15 a blur takes the place of the glass, which comes with macOS 26; with Reduce Transparency on in macOS, every window is filled), launch at login, the daily update check (with **Check now**), and the permission list (Accessibility, Microphone, and Speech Recognition in Hands-Free). Each permission row opens the matching System Settings pane; the logo tab is badged whenever a grant is missing.

<p align="center">
  <img src="docs/screenshots/general-paper.png" width="45%" alt="Settings, General tab in Paper: near-black text on a light page, thin lines between the groups, the symbols in the left margin">
  <img src="docs/screenshots/general-ink.png" width="45%" alt="Settings, General tab in Ink: the same page in warm white text on near-black">
</p>
<p align="center"><sub>The General tab in Auto Paper, one of the three themes drawn with lines in place of cards: Paper on a Mac set to light, Ink on a Mac set to dark. Drawn by the app itself with <code>scripts/screenshots.sh</code>, not taken from a display: the backdrop, the shadow and the window's edge are drawn by code.</sub></p>

Hover the **ⓘ** on any section, or next to one of the overlay's settings, for in-app help.

## Voice Input Modes

Three modes for speech-to-text, all using your local Whisper model. Transcribed text is typed directly into whatever app you have focused.

### Hold-to-Talk (default)

1. Hold **Ctrl** — recording starts immediately
2. Speak your message
3. Release **Ctrl** — audio is transcribed and inserted

### Press-to-Talk

1. Press **Ctrl** — recording starts (red indicator)
2. Speak your message
3. Press **Ctrl** again — audio is sent to Whisper for transcription
4. Text is inserted via Accessibility (native apps) or CGEvent Unicode typing (all others) — clipboard is never touched

### Hands-Free

No button press needed. "initiate" and "hold on" are heard only by Apple's on-device speech model. Your voice is never sent to Apple's servers. Without the model, Hands-Free stays off, and Settings → Dictation, the overlay and the menu bar say so. To get the model, open System Settings → Keyboard, turn Dictation on, and add English (United States) to its languages; then click **Check Again** in Settings → Dictation.

1. say **"initiate"**: recording starts (the indicator turns red)
2. speak your message
3. **3 seconds of silence** (the default; 3–20 s in Settings → Dictation): audio is transcribed, typed, and Return is pressed. When nothing was said, nothing is typed or sent
4. returns to listening for "initiate" again
5. say **"hold on"** during TTS playback — interrupts audio and starts recording

"initiate" is ignored while a reply plays and for about a second after, so a reply that says it never starts a recording. "hold on" still works while a reply plays.

> **Tip:** "Hold on" barge-in works best with headphones — without them the mic may pick up the TTS audio instead of your voice.

### Requirements

- **Microphone permission** — macOS will prompt on first use
- **Accessibility permission** — required for typing text into other apps. Grant in System Settings → Privacy & Security → Accessibility
- **Hands-Free only:** Speech Recognition permission, and Apple's on-device speech model for English (United States) — see [Hands-Free](#hands-free)

> **Note:** After rebuilding from source, you must remove and re-add the app in System Settings → Privacy & Security → Accessibility (macOS caches the code signature).

### App Focus

Both features live in **Settings → Dictation → App Focus** and require **Accessibility permission** (macOS will prompt you on first use).

#### Auto-Focus

Enable **Auto-Focus** to automatically bring a specific app to the front when you finish speaking. The app picker is searchable: type a name to filter across **every app installed on your Mac** (Word, WhatsApp, Slack, …), plus a curated **Favorites** section of dev/terminal apps (VS Code, Cursor, Windsurf, Zed, Xcode, Sublime Text, Nova, Fleet, Claude, Terminal, iTerm2, Warp, Alacritty, Ghostty), plus a **Custom…** entry to type any app name. Uses native `NSRunningApplication.activate()` — no System Events permission needed.

The text goes only to the chosen app, never to another one. When that app is not open, nothing is typed and Return is never pressed, Hands-Free included. The same holds without Auto-Focus when the app you dictated into quits before the text is ready. When that app is open but not in front, the text goes in only through Accessibility, which reaches that app alone; if that fails, nothing is typed. When another app comes to the front while text is typed key by key, typing stops. When the text is in but the app is not in front, Return is not pressed. Without Auto-Focus, with a window of Open Whisperer in front, the text goes to the app that was in front before it. When that app has quit, nothing is typed. Settings → Dictation, and the overlay in its Wave style, show why (for example "Not typed: Ghostty is not open (App Focus)."). A dictation that was not typed is in **Recent Dictations**, in the menu bar. While a menu of Open Whisperer is open, nothing is typed key by key: after a second the text stays in Recent Dictations. Known gap, found by reading the code and not seen happening: with Spotlight or another app's menu open, text typed key by key and Return can go there.

#### Auto-Submit

Enable **Auto-Submit** to automatically submit after every transcription — no trigger word needed. The transcribed text is typed and Enter is pressed. If you do say "send", "send it", "submit" or "enter" on its own at the end (its own sentence, or after a comma), that word is left out; so is "go ahead" as its own sentence. The same holds in Hands-Free.

**Barge-in:** a reply that is playing stops the moment recording starts (the trigger key pressed, or "hold on" said in Hands-Free), so there is no waiting for it to finish. In Hold-to-Talk, a shortcut with the trigger key (Ctrl+C with Ctrl as the key) only interrupts the reply: it goes on from the sentence that was cut.

### Fallback: macOS Dictation

If you prefer not to grant Accessibility permission, press **fn fn** to use built-in macOS dictation. Less accurate for technical terms, but works instantly with zero setup.

## How Spoken Replies Work

There's no special tag to add — voice mode works automatically. The app and its hooks coordinate so that only **voice-dictated** turns are spoken; turns you type stay silent:

1. When you dictate, the app records a fingerprint of the text it inserted.
2. The **UserPromptSubmit** hook recognizes that turn as a voice turn and quietly nudges the model to open its reply by calling an in-app `speak` tool with a short summary that stands alone.
3. The model calls `speak` and the app synthesizes it sentence-by-sentence on-device with Pocket TTS, so speech starts mid-turn, not after the whole reply lands. A sentence Pocket can't say (its model still downloading, or a failed run) is skipped; no other voice says it. So is a sentence in a language Pocket TTS has no model for: only English, Spanish, Italian, Portuguese, Dutch, German and French are spoken. When a whole reply can't be spoken (its voice still downloading, or a language with no voice), `speak` tells the agent so, and the reply stays on screen only. (There is no Stop hook; Pi uses an equivalent extension instead of a hook + tool.)

- **Screen**: you see the full detailed response
- **Speakers**: you hear the spoken opening summary

This "dictated turns only" behavior is the default. The **Speak** control in Settings → Voice changes *when* replies are spoken: **Only when I dictate** (the default), **On every turn**, or **Only when I'm needed** — which treats every turn as a candidate but speaks only when the turn ends on you (a question, a blocked step, an approval, or a failure), staying silent when work simply succeeded. Per-project override via `OW_TTS_RESPONSE`.

### Voice Style Levels

Choose how verbose that opening summary should be (set in **Settings → Voice → Length**):

| Level | Spoken summary |
|-------|----------------|
| **Terse** | One short sentence — just the key outcome |
| **Normal** | One plain sentence (default) |
| **Rich** | A sentence or two of summary (code/paths/tables described, not read literally) |
| **Full** | A spoken paragraph of four or five sentences that explains the reasoning and any trade-offs — still spoken prose, never lists or code |

## Configuration

Most settings are configured in the Settings window (voice, volume, language, hotkey, length, speak mode) and stored under `~/Library/Application Support/OpenWhisperer`. The hooks, the Pi extension and `speak.sh` also honor a few environment variables:

| Variable | Default | Used by | Description |
|----------|---------|---------|-------------|
| `TTS_VOICE` | the voice chosen in Settings | `speak.sh` | Voice id — an English voice (`pocket:heart`, `pocket:jane`, …) or Jane in another language (`pocket:de:jane`). Unset, `speak.sh` sends none and the app uses Settings' choice |
| `TTS_URL` | `http://localhost:<port>/v1/audio/speech`, with the port set in Settings → Advanced → **Server** (8000 by default) | `speak.sh` | Blocking synthesize-to-WAV endpoint |
| `TTS_VOLUME` | `1` | `speak.sh` | Playback volume (the in-app player uses Settings → Voice → **Volume** instead) |
| `OW_TTS_STYLE` | Settings → Voice → **Length** | hooks, Pi | Per-project spoken-summary length (`terse`/`normal`/`rich`/`full`); overrides the global `tts_style` |
| `OW_TTS_VOICE` | Settings → Voice → **Voice** | hooks, Pi | Per-project voice id: `pocket:<name>` (heart, jane, eve, vera, alba, michael) or `pocket:<lang>:jane` (es, it, pt, nl, de, fr); overrides the global `tts_voice`. A value that is not made of letters, digits, `_` and `:` (at most 32 characters) is ignored. An old Kokoro or Supertonic-3 id still works and is spoken in the closest Pocket voice: one in those six languages by that language's Jane, any other by Heart (female) or Michael (male) |
| `OW_TTS_RESPONSE` | Settings → Voice → **Speak** | hooks, Pi | Per-project response mode (`voice`/`always`/`needed`); overrides the global `tts_response_mode` |
| `OW_TTS_PERSONA` | Settings → Agents → **Persona** | hooks, Pi | Per-project persona (`auto`, or an id such as `british`/`japanese`/`dutch`); overrides the global `tts_persona`. An unrecognized value falls back to the voice's own persona rather than removing it |
| `OW_TTS_LANGUAGE` | — (no Settings control) | hooks, Pi | Per-project reply-language pin: the language every spoken reply is written in, for any voice, whatever the conversation is in. A code for a language Pocket TTS speaks (`en`, `es`, `it`, `pt`, `nl`, `de`, `fr`; `pt-BR` → Portuguese); `english` is accepted for `en`, anything else is ignored. Overrides the global `tts_language`, a hand-written file. Without it, a non-English voice's language is the *default* and the engine follows whatever the model writes, among those seven |

`OW_TTS_SPEED` and `tts_speed` are no longer read: Pocket TTS has no speed setting.

> **Tip:** A specific language beats auto-detect. It keeps short phrases from being taken for another language, and skips a decoding pass. Short phrases are most of what dictation produces. English is the default for exactly this reason; change it in Settings → Dictation if you dictate in something else. The exception is **Translate to English**, which auto-detects on purpose — you often don't know in advance what language you're about to hear, and pinning the wrong one garbles the result.

## Troubleshooting

**No audio after response:**
1. Check **Mute Spoken Replies** is off in the menu bar. While it is on, no reply is spoken.
2. Check the TTS server is running: `curl http://localhost:8000/v1/models`. If you changed the port in Settings → Advanced → **Server**, use that port instead of 8000.
3. Test TTS directly: `echo "hello" | ./scripts/speak.sh`. When nothing is spoken, it prints the reason (no server answering, or the server's error) and exits 1
4. Check Settings → Agents: when an agent is not fully connected, its row names what is missing. Click **Connect**
5. Check Settings → Voice → **Speak**. With **Only when I dictate** (the default), only **dictated** turns are spoken: typed prompts stay silent by design. **Only when I'm needed** also stays silent when a turn simply succeeded.
6. In Pi, send the prompt when Pi has finished. Open Whisperer does not see a prompt that is sent while Pi works, and asks for no spoken reply to it, whatever **Speak** is set to (tried with Pi 1.12.0).

**Hands-Free off ("on-device speech model missing" or "on-device speech failed"):**
1. Open System Settings → Keyboard, turn Dictation on, and add English (United States) to its languages
2. Click **Check Again** in Settings → Dictation (opening Settings → Dictation checks again too, when the model was missing)

**The menu bar icon is gone, and dictation still works:**
1. Open OpenWhisperer again from Finder, Spotlight or Launchpad: Settings opens. The app keeps running; nothing is lost
2. macOS hides menu bar icons it has no room for, without telling the app: beside a notch, or when the app in front has a long menu. Click the desktop, so that Finder is in front. If the icon comes back, that was the reason
3. To keep it in view, hold **Command** and drag the icon to the right, next to the clock. Let go of it inside the menu bar: dropped outside, the icon is removed and the app quits. Quit menu bar apps that are not needed, or remove their icons in **System Settings → Menu Bar**
4. The cause is not settled for every case. If the icon stays away with room to spare, open the app again and send the lines starting with "Reopened:" from Console (search for OpenWhisperer)

**The overlay is not where it was:** when the screen it was on is gone, it moves onto a screen that is left, and after the next start of the app it is at the bottom right corner. With **Show only while active** on, it is out of sight until a recording or a reply. To start over, quit the app and delete `overlay_position` in `~/Library/Application Support/OpenWhisperer`.

**The trigger key does nothing in a password field, or in a terminal with Secure Keyboard Entry on:** macOS hides the keys from every other app there, so Open Whisperer does not hear the trigger key, and nothing tells you. Click into another field, or switch **Secure Keyboard Entry** off.

**Push-to-talk not typing text:**
1. Check that Open Whisperer is allowed in **System Settings → Privacy & Security → Accessibility**
2. After an update or a rebuild, remove and re-add the app in **System Settings → Privacy & Security → Accessibility**, and allow the microphone again — macOS ties the grant to the exact build (see [First launch on a new Mac](#first-launch-on-a-new-mac))
3. Check the Events Log in Settings → Advanced → **Diagnostics** for diagnostic details

---

## Uninstall

1. Settings → Agents → **Disconnect** for each connected agent
2. Settings → Advanced → **Delete downloaded models** (about 2 GB)
3. Quit, and move OpenWhisperer from Applications to the Trash
4. What is left are the settings, in `~/Library/Application Support/OpenWhisperer`

## Building from Source

> **Tip:** You can ask your AI assistant (Claude, ChatGPT, etc.) to run these steps for you. Just paste the section below into your AI chat.

### Prerequisites

- Mac with Apple Silicon (M1 or later), macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`) — provides `swift`
- At least one supported agent: [Claude Code](https://claude.ai/claude-code), [Codex CLI](https://github.com/openai/codex), Antigravity or Pi
- [jq](https://jqlang.github.io/jq/) — only needed to run the hooks straight from the source tree (the built `.app` bundles its own copy). Install with one of:
  ```bash
  # Option A: Direct download (no package manager needed)
  # (into ~/.local/bin, which needs no admin rights; put it on your PATH if it isn't)
  mkdir -p ~/.local/bin && curl -fL -o ~/.local/bin/jq https://github.com/jqlang/jq/releases/download/jq-1.8.2/jq-macos-arm64 && chmod +x ~/.local/bin/jq

  # Option B: Homebrew (if you have it)
  brew install jq
  ```

There is **no Python, virtualenv, or `pip`/`uv` step** — speech-to-text and text-to-speech are native: WhisperKit for speech-to-text, in-process on the Apple Neural Engine (partly on the graphics processor on some Macs), and Kyutai's Pocket TTS program for text-to-speech, on the CPU (`build-dmg.sh` downloads it at a pinned release, checks it by sha256 and bundles it).

### Step 1: Build the app

```bash
git clone https://github.com/PerIPan/OpenWhisperer.git
cd OpenWhisperer/app
chmod +x build-dmg.sh
./build-dmg.sh
```

This produces `OpenWhisperer.app` and `OpenWhisperer-<version>.dmg` in `app/.build/`. Launch the app — on first launch it downloads the Whisper and Pocket TTS models, then starts the in-app TTS server on `localhost:8000` automatically. (For a plain debug build during development, run `swift build` from `app/`. On a Mac with only the Command Line Tools and the macOS 27 SDK, prefix it with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`, or any installed SDK below 27: that SDK's SwiftUI needs a macro plugin the Command Line Tools do not include. `build-dmg.sh` picks such an SDK by itself, and writes into the app which one it was: macOS 26 and later draw an app's titlebars and buttons by that.)

### Step 2: Wire up the hooks

The easiest path is the **Agents** tab's **Connect** button, which wires up the right integration for each agent (Claude Code, Codex CLI, Antigravity, or Pi — connect as many as you use). For Claude Code and Codex that means one `UserPromptSubmit` hook plus a `speak` MCP server; for Pi it drops in an extension. To do it by hand for Claude Code, add this `UserPromptSubmit` hook to `~/.claude/settings.json` (or a project's `.claude/settings.json`):

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [ { "type": "command", "command": "/absolute/path/to/OpenWhisperer/hooks/voice-context.sh", "timeout": 60 } ] }
    ]
  }
}
```

...and register the `speak` MCP server (in `~/.claude.json`) pointing at `http://localhost:8000/mcp`. Replace `/absolute/path/to/OpenWhisperer` with where you cloned the repo. The hook detects voice turns and nudges the model to call `speak`, which the app plays. That's all — no Stop hook, `CLAUDE.md`, or `[VOICE:]` tag is required. (Connect does both steps for you.)

### Running the TTS server headlessly

For testing or CI, the TTS server runs without the GUI. Pocket TTS speaks only from the packaged app, so run the built app:

```bash
cd app
./build-dmg.sh
.build/OpenWhisperer.app/Contents/MacOS/OpenWhisperer --serve-tts   # serves http://localhost:8000 (set TTS_PORT to change)
```

`swift run OpenWhisperer --serve-tts` also starts the server, but nothing is spoken there: `/v1/audio/speech` answers 500.

### Pictures of the overlay and the windows

`OpenWhisperer --render-overlay <folder>` draws the overlay in 47 states into PNG files, each over a white, a black and a coloured page, and exits. A theme that follows the Mac, as the default does, is drawn light and dark. No window is shown and no setting is changed. It works on a Mac without a display. The pictures show layout, sizes and contrast; they carry the glass's tint without its blur, and no motion.

`OpenWhisperer --render-windows <folder>` does the same for the windows, in the theme that is set: every Settings tab, every step of first-run setup, the last one also after Connect, Custom Vocabulary, Record Voice & Text and the setup instructions of an agent, with a list of their sizes. A theme that follows the Mac is drawn light and dark. The glass itself is not in these pictures, neither its blur nor its tint: only the theme's colour that lies over it. No window is shown, no setting is changed, no permission is asked for, and no speech model or server is started. It ends with an error that names the picture when a window cuts off its content or is larger than it.

`scripts/screenshots.sh <folder> [theme]` builds the app and draws the pictures for this page and the website, in Light Glass when no theme is named: the windows and the overlay are the app's own drawing in a staged state. The backdrop, the shadow and the window's edge are drawn by code, and so is a stand-in for the glass: that backdrop, blurred, under the theme's tint. They are not photographs of a display.

### For other programs on the same Mac

The app's server answers only programs on the Mac itself, and refuses every request that carries an `Origin` header (a web page). Its port is 8000, or the number in `~/Library/Application Support/OpenWhisperer/tts_port` when that file exists. Since 2.2.0 two calls let another program, such as [hcGUI](https://github.com/PerIPan/herdr-core-GUI), work beside the app: ask what it is doing, and stop one text it had spoken.

- `GET /v1/state` → `{"app":"OpenWhisperer","version":"…","recording":false,"speaking":false,"muted":false,"submits":false,"focus":null,"target":null,"dictation":null}`. `recording`: a dictation is under way, until its text is typed. `speaking`: a text sounds or waits. `muted`: Mute Spoken Replies is on. `submits`: Return is pressed after a dictation. `focus`: the App Focus app, `bundleid:<id>` or a name. `target`: the app the newest dictation was typed into, in the same form. A 404 means 2.1.2 or older
  - `dictation`: the newest dictation, for example `{"at":1798294221482,"enter":true,"typed":null}`. Null until the first one after the start of the app, and when the note of the newest one could not be written. An answer without this key comes from 2.2.1 or older
    - `at`: when its note was written, in milliseconds since 1970. A new `at` is a new dictation. The note is the file with the fingerprint of the text, which the agents' hooks look for (see [How Spoken Replies Work](#how-spoken-replies-work))
    - `enter`: Return is planned after this text. Only a plan: the app the text goes to may not come to the front. False when Return is held back for this one text, which `submits`, the setting, does not tell
    - `typed`: null, not known yet; true, the whole text was handed over (macOS does not always tell whether the other app took it); false, not typed or not all of it, and its note is removed
- `POST /v1/audio/play` with `{"input":"…","voice":"pocket:vera"}` → `202 {"status":"accepted","id":"…"}`. `voice` is optional; the ids are those of Settings → Voice (`pocket:heart`, `pocket:jane`, `pocket:eve`, `pocket:michael`, `pocket:vera`, `pocket:alba`, `pocket:de:jane` and the five other languages). Nothing is played, and the answer says so, when replies are muted (`"muted"`) or when the text can't be spoken, or 32 texts already wait (`"not_spoken"`, with the reason in `message`). Without a text, or when the body is not valid JSON, the answer is 400
  - `from` is optional: the name of who speaks, 32 characters at most. Shown in the overlay while that text is read aloud, in the Wave and LED Bars styles only; never spoken, stored or logged. `"from":"atlas"` shows "atlas speaks" on a line under the wave or the bars, and the overlay is one line higher while it shows. A longer name is cut. At the overlay's smallest width about 14 letters fit under the wave and 20 under the bars: "speaks" stays in view, and the tooltip has the rest of the name. Letters, digits and the signs of a US keyboard stay; a colon, an emoji and every other sign become a space. The answer is the same with and without a name, and an empty or a too long name, or one cut inside an emoji, does not cost the text. A name with a raw line break in it, or one cut inside an escape, makes the body invalid JSON, which is answered 400 like any other. 2.2.1 and older ignore `from`
- `POST /v1/audio/stop` with `{"id":"…"}` → `{"status":"stopped"}`, or `{"status":"not_playing"}` when that text is over. Only that one text is stopped: the others are still spoken. Without an id the answer is 400; there is no "stop everything"
- `GET /v1/events` → what `GET /v1/state` answers, as a line, at once and again at each change. See [The stream of changes](#the-stream-of-changes)

Besides every request with an `Origin` header, the server refuses every GET that carries a `Sec-Fetch-Site` header, with 403. By the web standards a browser sends that header with every request to `localhost`, for a page and for an address typed by hand, and a page can't leave it out. Without this rule a page opened from the server's own address could read what the app is doing, because a browser sends no `Origin` header with such a GET. The POST calls rely on the `Origin` header, which a browser sends with every POST of a page. curl and hcGUI send neither header, and are answered.

The server answers only under the addresses `localhost`, `127.0.0.1` and `[::1]`, and refuses a request to any other name or address with 403. `http://[::]:8000` reaches the Mac itself too, and Chromium sends no `Sec-Fetch-Site` header there.

Tried on 28 December 2026 without a display, with pages opened from the server's own address: Chromium 156, Firefox 160 and the WebKit of macOS 27.2.1. From `localhost`, `127.0.0.1` and `[::1]` every GET and every POST got 403. The same in Chromium from `[::]` and `0.0.0.0`, which the other two do not open. The server ran by itself for this, without the app and without a voice. Not tried: Safari itself, and a browser on a display.

Every account on the Mac reaches these calls, and sees that Open Whisperer runs and in which release, when something is dictated, into which app, and about how long it is. The dictated words and their fingerprint are in none of the answers.

A `User-Agent` header is optional and changes no answer. When it is the name of a program that Open Whisperer knows (`hcGUI`, or `hcGUI/<version>`), Settings → Agents → **Integrations** shows that program as connected, as described above. The name is neither logged nor stored.

#### The stream of changes

`GET /v1/events` stays open and sends one line for each change, so a program does not have to ask again and again:

```
$ curl -N -H 'X-OpenWhisperer-Events: 1' http://localhost:8000/v1/events
{"app":"OpenWhisperer","dictation":null,"focus":null,"muted":false,"recording":false,"speaking":false,"submits":true,"target":null,"version":"…"}
```

Every line is what `GET /v1/state` would answer at that moment. The first line comes at once, the next ones when `recording`, `speaking`, `muted`, `target` or `dictation` changes. `submits` and `focus` are right in every line, but a change of these two alone sends none. While nothing changes, nothing is sent. The answer is `200` with `application/x-ndjson`, and it ends with the connection: when the server stops, when its port is changed, and when the app quits.

- **Refused:** `400` without the header `X-OpenWhisperer-Events: 1`, which a web page can't send with an image, a link or a form. `403` for a web browser, as above. `503` when 16 connections already read the stream, with the reason in `error`. A 404 means 2.2.1 or older
- **The note is on disk before the line with its `at` is sent.** `target` belongs to that dictation in the line where its `at` first appears; a line just before it can show the new `target` beside the older `at`
- **Changes that fall together make one line.** A value that goes there and back at once may make none. The order of `speaking` against the dictation is not promised
- **Nothing was typed** (after a bare trigger word such as "send", Return may still have been pressed) when `recording` turned true and false and `dictation` is not null and the same as before

Rules for a reader:

1. Only the last line counts. Look at the time in `dictation`, in every line.
2. Ignore keys you do not know, and skip a line without `app`: it is something newer.
3. No line for a minute: connect again. The connection ended: wait a second, read `tts_port`, connect.
4. Anything but 200: ask `/v1/state` as before, and try the stream again in a minute.
5. `recording:true` alone can be a shortcut (Ctrl+C with Ctrl as the key). Wait 0.2 s before showing it.
6. When the answer of another call contradicts the last line (hcGUI asks `/v1/state` before each `play`), connect again.

The stream tells nothing that `GET /v1/state` does not tell, only sooner. Every account on the Mac can read both. It learns that Open Whisperer runs and in which release (`version`); when a recording starts and ends, when the text is typed, into which app, whether the whole text was typed, and whether Return is planned; whether Return is pressed after dictations (`submits`); when a text is read aloud; whether replies are muted, and the App Focus app. From the times it learns about how long each was. When a text is typed key by key, the time this takes tells about how many characters it has. It never learns the dictated words or their fingerprint, nor what is read aloud.

## File Structure

```
OpenWhisperer/
├── CLAUDE.md                 # Orientation for AI assistants working on this repo
├── AGENTS.md                 # Project rules, commands and architecture (the detailed one)
├── CHANGELOG.md              # The release notes, from 1.5.0 on
├── docs/                     # Design specs and implementation plans
├── hooks/
│   ├── voice-context.sh      # Claude Code / Codex UserPromptSubmit hook — voice-turn detection
│   ├── voice-shared.sh       # Shared voice-turn classification logic
│   └── agy-previnvocation.sh # Antigravity PreInvocation hook
├── pi/
│   └── openwhisperer.ts      # Pi extension (speak tool + voice-turn nudge)
├── scripts/
│   ├── screenshots.sh        # Draws the pictures of this page and the website
│   └── speak.sh              # Standalone TTS utility (pipe text to hear it)
└── app/                      # macOS menu bar app (Swift Package)
    ├── Package.swift
    ├── Sources/
    │   ├── OpenWhisperer/     # App + native STT (WhisperKit) + TTS (Pocket TTS)
    │   │   ├── FirstRun/       # First-launch setup sheet
    │   │   └── Settings/       # Settings window tabs
    │   └── OpenWhispererKit/  # Pure, unit-tested logic
    ├── Tests/
    ├── Resources/
    └── build-dmg.sh          # Build the .app + .dmg
```

## Contributing

Contributions are welcome! Feel free to open issues or submit pull requests. Whether it's bug fixes, new features, documentation improvements, or voice model suggestions — all contributions are appreciated.

## Acknowledgments

The native rewrite at the heart of this app — replacing the out-of-process Python server with fully in-process Swift speech-to-text and text-to-speech (FluidAudio), in-process streaming playback and barge-in, and the tagless voice-turn handshake — was contributed by [**Hakan Ensari**](https://github.com/hakanensari) ([fork](https://github.com/hakanensari/OpenWhisperer)). It removed the Python/venv stack entirely and made the app notarizable. Thank you!

## Credits

- [WhisperKit](https://github.com/argmaxinc/WhisperKit) — on-device speech-to-text (CoreML / Apple Neural Engine)
- [Pocket TTS](https://github.com/kyutai-labs/pocket-tts) by Kyutai — the voice engine, in English, Spanish, Italian, Portuguese, Dutch, German and French (program MIT, models and voices [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)); its voices Jane (in all seven languages), Eve, Vera and Michael come from the VCTK corpus (University of Edinburgh), Alba from Alba MacKenna
- **Heart** — Kokoro's af_heart cloned onto Pocket TTS, made for [Estia](https://estia.one); full credits and licences in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)
- [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad — its voice af_heart, which Heart is cloned from (Apache-2.0)
- [jq](https://jqlang.github.io/jq/) — JSON processor (used by the hooks)
- [Claude Code](https://claude.ai/claude-code) — Anthropic's CLI
- [Codex CLI](https://github.com/openai/codex) — OpenAI's CLI agent

## License

MIT
