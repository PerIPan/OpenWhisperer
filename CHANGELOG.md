# Changelog

The release notes of Open Whisperer, the newest first; the two newest are also in the [README](README.md#whats-new). The releases before 1.5.0, and 1.10.0, 1.10.1 and 1.11.0, have their notes only on the [releases page on GitHub](https://github.com/PerIPan/OpenWhisperer/releases).

<!-- The notes stand here as in the README. One that links to another section of the README needs that section's anchor in the next line. -->
<a id="the-stream-of-changes"></a><a id="first-launch-on-a-new-mac"></a>Two sections of the README that the notes link to: [The stream of changes](README.md#the-stream-of-changes) and [First launch on a new Mac](README.md#first-launch-on-a-new-mac).

## 2.3.1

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

## 2.3.0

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

## 2.2.1

Glass on the app's windows, three glass themes, a faster wave, and hcGUI in Settings.

**Glass**
- **The app's windows are glass** in the three new themes. What is behind them shows through Settings, first-run setup, Custom Vocabulary, Record Voice & Text, the setup instructions of each agent and the events log. Text never sits on bare glass: it is on cards and plates of the theme's colour. On macOS 14 and 15 a blur takes the place of the glass, which comes with macOS 26.
- **Three new themes: Light Glass, Dark Glass and Auto Glass.** Light Glass is the default. Auto Glass is Light Glass or Dark Glass, as the Mac is set. The six themes of 2.2.0 stay, filled as before.
- **With Reduce Transparency on in macOS, the windows are filled.** With Increase Contrast, every card and plate is solid.
- **Card headers take a new theme's colours at once.** They kept the old theme's until the tab was left.
- **First-run setup grows for its status lines.** Several failures at once were drawn over the buttons at the bottom.

**Overlay**
- **The wave opens in about 0.6 seconds** at the overlay's smallest width, and in under a second in a wider one. On a microphone that delivers its sound ten times a second it took over three seconds.
- **The speaking wave moves 1.6 times as fast,** and the overlay fades in in 0.08 seconds (0.15 before).

**Settings**
- **Hold-to-Talk comes first** wherever the three modes are listed. It is the default, as before.
- **Overlay face, Show only while active and Dictations kept in view** have their explanations behind an ⓘ beside each, not as text under them.

**Integrations**
- **Settings → Agents ends with Integrations:** programs on the same Mac that use Open Whisperer's local server. The first is [hcGUI](https://github.com/PerIPan/herdr-core-GUI), a sidebar and a tab bar for herdr-core terminals and coding agents, in one Ghostty window. With its voice on, one line of Claude Code's answer to a dictated prompt is spoken by Open Whisperer; a voice can be chosen for each agent. A Claude Code on the same Mac that is connected in Settings → Agents is read aloud by Open Whisperer itself, in the voice of Settings → Voice, not by hcGUI; Disconnect leaves it to hcGUI, which then needs its own two hooks on that Mac.
- **A green light says that hcGUI called** in the 10 seconds before the tab was opened or **Check again** was pressed. Nothing is written into hcGUI's files, and its name is neither logged nor stored. hcGUI's voice comes with its release 1.4.0. Its releases up to 1.3.0 have no voice: with those the light stays off.

**After the update:** a copy whose theme was never changed opens in Light Glass; every other copy keeps its theme. Champagne, the default until now, is in Settings → General → Themes. The agents' hooks and Pi's extension are unchanged since 2.1.2: nothing to approve or reload. After an update from 2.1.1 or older, run `/reload` in Pi.

## 2.2.0

A new overlay, and fixes from a second review of the whole app.

**Overlay**
- **A dictation's text is shown in full.** It wraps, and the overlay grows for it, up to half the screen; a longer text scrolls. Through 2.1.2 it was cut after one line.
- **Small at rest:** a badge and a wave, 180 × 44 points. The badge shows the state: resting, recording, transcribing, speaking, listening, a problem.
- **Glass is the default face.** What is behind the overlay shows through it; text and wave sit on plates of the theme's colour. **Theme colour**, in Settings → Dictation, fills the overlay as before. With Reduce Transparency on in macOS, the overlay is always filled.
- **Show only while active,** in Settings → Dictation: hidden at rest; shown while recording, transcribing and reading aloud, and for messages.
- **It can be moved again.** A drag anywhere on it moves it, and its place is kept. Through 2.1.2 it could stay stuck where it was.
- **A click on it never takes the keyboard** from the app in front. A click on a dictation copies it.
- **Dictations kept in view:** none by default, or the last one, two or three.
- **Messages are shown in full,** not cut to the overlay's width.

**Menu bar icon**
- **Opening Open Whisperer again while it runs opens Settings.** macOS hides menu bar icons it has no room for, beside the notch for example; the app then stays reachable from Applications or Spotlight. Before, opening it again did nothing.

**Dictation**
- **What goes wrong is said in the overlay.** A dictation that could not be transcribed used to end without a word; the overlay now says so, and says when the words are lost.
- **A key touched late in a hold no longer deletes the dictation.** After the first 2 seconds, the recording ends there, goes to Recent Dictations and is not typed. In the first 2 seconds the press is a shortcut, as before, and nothing is recorded.
- **A press that records nothing says so.** While the last dictation was still being transcribed or typed, a new press did nothing; the overlay now says "Not recording: the last dictation was not finished yet."
- **Hands-Free stops a recording after 10 minutes,** as the other modes do: kept in Recent Dictations, never typed. In a room that had become louder it could record without end, then type and send all of it.
- **Switching between Hold-to-Talk and Press-to-Talk no longer throws away a dictation** under way.

**Spoken replies**
- **A shortcut no longer ends a spoken reply.** With Ctrl as the key, every Ctrl+C while a reply played ended it and every reply that waited. The reply now goes on from the sentence that was cut.
- **A line of only symbols or an emoji is skipped.** It was spoken as about a second of noise.
- **Replies come back by themselves after a failed check of the app's own files,** for example while the app was being replaced on disk. Before, they stayed silent until Try Again or a restart.
- **When the voice server stops by itself, the app says so,** in Settings and in the menu bar, and Try Again starts it. Before, it still said "Running".
- **Many `speak.sh` calls at once take turns.** Before, they could pause the voice for every agent. A cancelled call stops its work.
- **The first reply after launch no longer waits** for language detection to load.

**For other programs on the same Mac**
- **`GET /v1/state`** answers what the app is doing: recording, speaking, muted, whether Return is pressed after a dictation, the App Focus app, and the app the last dictation went to.
- **`POST /v1/audio/play` answers an id,** and **`POST /v1/audio/stop`** stops the text with that id and no other.
- As before, only programs on the same Mac reach these calls, and a request from a web page is refused.

**After the update:** an overlay that was never resized becomes the small one; a width set by hand is kept. The agents' hooks and Pi's extension are unchanged: nothing to approve or reload.

## 2.1.2

A bug-fix release, from a review of the whole app.

**Dictation**
- **Words are no longer cut before they are sent.** With Auto-Submit or Hands-Free, "center" became "c" and "Don't send" became "Don't". Now a spoken "send", "send it", "submit" or "enter" is removed only when it stands apart: said alone, as its own last sentence, or after a comma. "Go ahead" is removed only alone or as its own last sentence.
- **Silence types nothing.** A recording without speech used to be typed as "you" or "Thank you."; the app now says "Nothing heard."
- **The end of a long dictation is no longer lost** in languages other than English or with a custom vocabulary. If a part can't be transcribed, the app says so.
- **Recent Dictations, in the menu bar,** holds the last 10. A click copies one. The list is never saved to disk and is gone when the app quits.
- **A shortcut with the mouse is not a dictation:** Ctrl+click and Ctrl+scroll cancel the recording, as Ctrl+C already did, when they come within a second of pressing the trigger key. Later clicks and scrolls change nothing.
- **No crash without a microphone.** The app says "No microphone is connected." A microphone that changes during a recording no longer ends it.
- **Text typed key by key stops when another app comes to the front;** the rest is not typed there and Return is not pressed.
- **Custom vocabulary leaves real words alone:** with "Claude" in the list, "the cloud is down" stays as said.
- **A dictation made during the first model download is kept** and typed when the model is ready.
- **A new trigger key works at once,** without a restart.

**Privacy**
- **What you say is no longer written to a log.** Through 2.1.1 the text of each dictation went to the macOS system log, and Hands-Free wrote what it heard to a debug file, whose last lines were part of Copy Diagnostics. Those lines are deleted when 2.1.2 starts.
- **A web page can no longer make the app speak,** not even one served from the same Mac.

**Newer Macs**
- **M6:** the larger part of the speech model runs on the graphics processor. On the Neural Engine, preparing it took more than 15 minutes and wrote tens of GB to the disk.
- **M1, M2 and M3 with macOS 27:** the same change, because macOS 27 no longer runs a model of that size on their Neural Engine. Not measured by us on these Macs.

**Spoken replies**
- **The Mac goes to sleep by itself again** after a spoken reply.
- **Connecting or unplugging headphones no longer ends a reply.** It goes on from the start of the sentence that was cut.
- **Claude Code gets the `speak` tool from the start of a session,** without searching for it first.
- **A second dictation no longer cancels the reply to the first.**
- **Prices are read in full** ($3.5, $20 million), and numbered lists are read with each number at its own item.

**Agents and settings**
- **Disconnect** for each agent, in Settings → Agents. It removes only Open Whisperer's entries.
- **Your own files are left alone.** A "## Voice Mode" section you wrote in `CLAUDE.md` is no longer removed, linked settings files stay linked, and other apps' models in `~/Documents/huggingface` are neither moved nor deleted.
- **When port 8000 is used by another program,** Settings says so and the port can be changed there.
- **Setup is readable in Dark Mode,** and says "ready" only when both models are.
- **VoiceOver reads the checkboxes, help texts and sliders,** and Reduce Motion stops the moving wave.

**After the update:** run `/reload` in Pi. Codex asks once more to approve the hook if you click Reconnect.

## 2.1.1

- **Dictation goes only to the app it is meant for, or nowhere.** When the App Focus app is not open, or the app you dictated into quits or does not come to the front, nothing is typed into another app and Return is never pressed there. Settings → Dictation, and the overlay in its Wave style, say why ("Not typed: Ghostty is not open (App Focus).").
- **App Focus names typed by hand match more apps:** case is ignored, and the app's file name works too ("Visual Studio Code" finds Code).
- **A frozen app holds Open Whisperer for at most 2 seconds,** not about 6, when it is asked for its text field.
- **Saying only "send" no longer deletes selected text.** With Auto-Submit, Return is still pressed.
- **Long spoken replies from `/v1/audio/speech` are no longer cut off after 10 seconds.**
- **The overlay keeps its number of transcript lines** after a restart.
- **Pi's speak tool reports a failure** when the server on its port answers with an error, instead of "Speaking.". When nothing answers, it now also tells the model not to retry. Run `/reload` in Pi, or restart it, to load it.
- **`scripts/speak.sh` says why nothing was spoken,** and exits with an error.
- **The bundled jq runs on every Mac.** Through 2.1.0 the DMG could carry a jq that needed Homebrew; on a Mac without Homebrew and without its own jq (macOS 14), no reply was spoken.
- **Building from source works with only the Command Line Tools,** even when their default SDK is macOS 27: `build-dmg.sh` builds with the newest installed SDK below 27, and stops with a message if there is none.

## 2.1.0

- **Pocket TTS is the only voice.** Kokoro and Supertonic-3 are removed (Supertonic's development has ended).
- **Seven languages are spoken:** English, and Jane in Spanish, Italian, Portuguese, Dutch, German and French. A reply in any other language stays on screen only, and the agent is told so.
- **Your voice moves once:** a Kokoro or Supertonic-3 voice in one of those six languages becomes Jane in that language; any other becomes Heart (female) or Michael (male). Polish, Russian, Korean, Japanese and the other Supertonic-3 languages have no voice now.
- **No stand-in voice:** a line Pocket TTS can't say, or one asked for while its model downloads, is not spoken. Settings → General shows the download in MB, and why when it fails; the menu bar shows an hourglass until the voice is ready.
- **No Speed slider:** Pocket TTS has no speed setting.
- **Hands-Free listens on the Mac only.** "initiate" and "hold on" are recognized by Apple's on-device speech model, never Apple's servers. Without that model Hands-Free stays off, and Settings → Dictation says how to add it.
- **Connect never overwrites a broken settings file:** if `~/.claude/settings.json` or Antigravity's `hooks.json` isn't valid JSON, Connect says so and leaves it as it is.
- **Pi's extension is updated at launch:** run `/reload` in Pi, or restart it, to load the new one.
- **Old voice files stay until removed:** Settings → Advanced → Remove old voice files.

## 2.0.9

- **A new voice: Heart.** Spoken replies now come from **Pocket TTS**, Kyutai's small, fast text-to-speech model, and the default voice is **Heart** — Kokoro's af_heart, the voice OpenWhisperer has spoken in by default all along, cloned onto Pocket. If you use af_heart today you're moved to Heart once; pick **Heart (Kokoro)** in Settings → Voice to go back.
- **Five more English voices** — Jane, Eve, Vera, Alba and Michael, each downloaded the first time you choose it (~6–7 MB).
- **Runs on your Mac, sandboxed.** Pocket runs on the CPU, one sentence at a time, inside a macOS sandbox with no network access, no other program and nothing written. A typical sentence takes about a third of a second, so a reply starts almost at once. The program ships inside the app; its model (~219 MB) downloads in the background the first time you launch.
- **Kokoro stays as the backup.** Anything Pocket can't say — while its model is still downloading, or if a run fails — Kokoro says in a matching voice, so a reply is never silent. Kokoro's other voices and languages, and Supertonic-3's, are unchanged.
- **Speed applies to Kokoro and Supertonic voices.** Pocket speaks at its own pace (Heart's is close to af_heart at the default 1.1×).
- The download is larger (~24 MB) because the Pocket program and Heart ship inside it. Credits and licences: `THIRD_PARTY_NOTICES.md`.

## 2.0.8

- **Hold-to-talk no longer sticks in recording.** Pressing a shortcut while holding the trigger key — Ctrl+C with Ctrl as the trigger, which terminal users do all day — used to leave the recording running until your next tap, which then typed everything captured in between. A shortcut during a hold now cancels that recording. A key release macOS never reports (it happens in password fields and Secure Keyboard Entry terminals) is also recovered within about half a second. ([#26](https://github.com/PerIPan/OpenWhisperer/issues/26))
- **Mute spoken replies from the menu bar.** A **Mute Spoken Replies** toggle silences every agent's spoken replies — for a call, or music — without touching dictation. Muting stops whatever is playing; the menu bar icon shows a slashed speaker while it's on, and the agent is told its reply wasn't spoken so it won't retry. ([#51](https://github.com/PerIPan/OpenWhisperer/issues/51))
- **The app tells you when a newer version is out.** Once a day it asks GitHub for the latest version number — nothing about you or what you say is sent — and offers the release page in the menu bar and in Settings → General. It never downloads or installs anything. Turn it off in Settings → General if you'd rather it didn't ask.
- **Changing the TTS port no longer disconnects your agents.** The port in Settings → Advanced wasn't saved, and every agent was pointed at port 8000 regardless, so changing it quietly took the `speak` tool away from all of them. The port now sticks, and connected agents follow it.
- **Long dictations while translating no longer time out.** The transcription watchdog allowed a flat 35 seconds, which the slower translating model ran past somewhere beyond a minute of speech — losing the whole recording. The budget now grows with the length of what you said. Recordings also stop themselves at ten minutes, so a forgotten press-to-talk can't record forever; the transcript is kept in the overlay's transcript lines (since 2.1.2 also in Recent Dictations, in the menu bar) rather than typed into whatever app happens to be in front.
- **The Install link pointed at the previous version.** Fixed, and now checked at build time so it can't drift again. There's also a proper [first-launch guide](#first-launch-on-a-new-mac) for a new Mac: Gatekeeper on macOS 15, and why permissions must be granted again after every update.
- Speech engine updated to WhisperKit 1.1.1 (crash fixes; same speed).

## 2.0.7

- **Translate as you dictate.** Speak Dutch, German, Spanish — anything Whisper knows — and get **English text** typed into whatever app you're in. Useful well beyond coding: follow a conversation you don't speak. Toggle it straight from the **menu bar**, or in **Settings → Advanced**.
- It needs a different speech model, because the fast one the app ships with genuinely cannot translate — OpenAI left translation out of its training, so asking it to translate silently returns the original language. Ticking the box asks first, then downloads about 948 MB once. Dictation is a bit slower while translation is on, and normal dictation is completely unaffected when it's off.
- While translating, the spoken language is detected automatically — your Dictate → Language choice is ignored, and restored when you turn translation off. Mixing languages mid-conversation works: English stays English, everything else arrives in English.
- **"Delete models" now actually frees everything.** The compiled Neural Engine cache the installed app builds — a few hundred MB — was invisible to it, so it was never counted or reclaimed.

## 2.0.6

- **Dictation works in iTerm2 again.** Transcribed text wasn't being inserted there at all — and because Auto-Submit's Enter *was* delivered, you got an empty command submitted instead. The accessibility write reported success while silently doing nothing, so the app never fell back to the typing path that works. Writes are now verified rather than trusted, on every app. Thanks to [@natronite](https://github.com/natronite) for the report and the diagnosis ([#49](https://github.com/PerIPan/OpenWhisperer/issues/49)).
- **Multilingual voices follow the language you write in.** A `supertonic:de:M1` voice used to be a hard pin to German — ask for a reply in English and the model would refuse, citing the instruction. Now the engine detects the language of each sentence on-device and speaks it in that language, keeping the same speaker. Kokoro voices are unchanged: a Kokoro voice *is* its language.
- **Pin the reply language if you want one.** `tts_language` (or `OW_TTS_LANGUAGE` per project) names the language every spoken reply is written in, for any voice, whatever the conversation is in.
- **Half the download size.** The app bundle is roughly half what the last build was — a text-normalization engine that OpenWhisperer never actually used is no longer linked in.
- **Audio engine upgraded** to FluidAudio 0.15.8: better handling of possessives in spoken replies, plus a batch of speech-recognition fixes.
- **Note for `scripts/speak.sh` users:** the blocking `/v1/audio/speech` endpoint is about 10 dB quieter, because it now returns the model's native level instead of normalizing each clip to full scale. Spoken replies are unaffected — different path, same loudness as before.

## 2.0.5

- **The speaking indicator works in every mode.** The "Playing…" status and the speaker icon on the voice preview button only ever updated in Hands-Free; in Press-to-Talk and Hold-to-Talk they were permanently dark. Playback state is now published inside the app rather than polled off disk, so they follow real playback everywhere — and react immediately instead of up to a third of a second late.
- **No more frozen bars on the overlay.** Leaving Hands-Free mid-listen could strand the last analyzer frame on screen, redrawing at 30 fps indefinitely instead of going quiet.
- **The audio spectrum is only analyzed when something draws it.** Every audio buffer was reduced to 96 frequency bands on both the microphone and playback paths, including for the default overlay style, which doesn't display them. That work is now skipped unless a spectrum is actually on screen.
- **Quieter background timers.** Two polls that run for the whole life of the app now let macOS batch their wakeups.
- **The debug log is capped.** `paste_debug.log` had no size limit and grew for the life of an install.

## 2.0.4

- **Speech-to-text moved to upstream WhisperKit 1.1.0.** The app had been pinned to a fork carrying a one-line fix, without which *any* custom vocabulary made every dictation come back empty. Argmax shipped that fix upstream, so the fork is gone from the dependency graph.
- **Custom vocabulary is safe to use again** — that's the fix above, in practical terms.
- **Codex hooks move to `~/.codex/hooks.json`.** Codex warns when hooks are split between `hooks.json` and an inline `[hooks]` table in `config.toml`; it now writes only the former. Reconnect Codex in Settings → Agents to move an existing install.
- **Pi gets the persona and reply-language layers** it was missing, so a spoken reply on Pi now matches Claude Code and Codex.
- **No more "SDK auth failed" noise on Claude Code start.** Claude Code probes for an OAuth endpoint before connecting; the server answered with an empty body, which its SDK parsed as a malformed OAuth error and logged every time. It now answers with a proper JSON body.

## 2.0.3

- **First-run setup** — a four-pane sheet on first launch: permissions, dictation, voice, and connecting your coding agent. It replaces being dropped into Settings with a wall of JSON over it, and carries model-download progress the whole way through. Skippable at every step, and reopenable any time from the menu bar → **Setup…**.
- **Personas are no longer a secret.** Choosing a voice has always attached a national character to every spoken reply — French dry and faintly unimpressed, Hindi irrepressibly helpful — and nothing in the app ever said so. The voice picker now names each language group's persona, and the selected one is spelled out under the picker.
- **Pick a persona yourself** — Settings → Voice → **Persona**. Defaults to **Automatic**, which is the voice's own character, so nothing changes unless you change it. Multilingual (Supertonic) voices get no persona automatically; selecting one here is currently the only way to give them any.
- **Larger type** throughout the windows. The overlay is untouched.

## 2.0.1

- **Six themes** — Settings → General → **Themes**. **Cream** is the original look and **Champagne** the default; **Light** and **Dark** are neutral greyscale; **Pastel**, **Champagne** and **Sky** come from the Authé design system. Settings and the dictation overlay follow your choice.
- **Only Cream follows your Mac's light/dark setting.** Every other theme holds its look whatever macOS is doing — each one says so under the picker.

## 2.0.0

- **It speaks Dutch, German, Polish, Russian and Ukrainian** — languages Kokoro has no voice for. Until now those replies were read aloud by an *English* voice, which isn't "accented" so much as unintelligible: feed the old Dutch audio to a speech recognizer and it comes back as `"D test Slagin New Alemolol."` (~100% error). The new voices come back as the sentence (~4%).
- **A second engine, picked by measurement** — **Supertonic-3** runs alongside Kokoro (both already inside the app's speech library, so there's no new binary to trust). It's ~10× faster than the existing English voices on the Neural Engine, so spoken replies start sooner.
- **Your reply is written in the voice's language** — picking a Dutch voice isn't enough on its own, since a Dutch voice reading English text helps nobody. Your agent is now told to write the spoken summary in that language; your on-screen reply is untouched.
- **Nothing changes if you're on English** — the multilingual model (~264 MB) downloads only when you actually pick one of these voices, and every existing voice setting keeps working.
- **A "Full" length and an "Only when I'm needed" mode** — Full speaks a paragraph that explains the reasoning rather than just summarizing. "Only when I'm needed" stays silent while work succeeds and speaks up only when the turn ends on you: a question, a blocked step, an approval, or a failure — so you can walk away from a long run and be told when you're wanted.
- **Smaller Settings window**, a **Record Voice & Text** entry in the menu bar (placeholder for now), and a quieter overlay and Agents tab.

## 1.6.0

- **Two more agents — Antigravity & Pi** — spoken replies now work beyond Claude Code and Codex in the **Antigravity** CLI (`agy`) and **Pi**. Pick your agent in the **Agents** settings and **Auto-Apply** wires it up: Claude Code, Codex, and Antigravity get a hook plus a `speak` tool; Pi gets a drop-in extension.
- **Voice personas** — pick a voice with a national accent and the reply is written to match its character: the British voice turns dry and deadpan, the Italian voice warm and expressive, the Japanese voice courteous and understated, and so on across nine accents. It colors tone only — it never changes the facts.
- **Mid-turn speaking** — replies are spoken through an in-app `speak` tool the agent calls, so speech can start mid-turn instead of only after the whole reply lands. (Pi uses an equivalent extension.)
- **Adjustable speaking speed** — a **Speed** slider in Voice Settings sets how fast replies are spoken (0.7×–1.5×, default 1.1×). Per-project override via `OW_TTS_SPEED`.
- **Simpler Response modes** — the little-used "when Text" option is gone; **Response** is now **when Voice** (dictated turns only, the default) or **Always**.
- **Steadier voice handling** — an invalid voice name from the model is ignored (it falls back to your selected voice) instead of erroring, and the transcription overlay now takes the first click even when the app is in the background — click any line to copy it.

## 1.5.2

- **Will-speak indicator** — the menu bar icon turns into a speaker (and the status pill reads **Standby · will speak**) whenever your next dictated turn's reply is set to be spoken, so a turn that silently *won't* speak (you edited the prompt, or dictated twice into one input) no longer looks like a bug. It only lights up when you dictate into a terminal or editor — dictating into WhatsApp, Safari, or Mail leaves it dark.
- **Overlay transcription history** — the floating overlay's transcript pane now shows each dictation as it happens (it had been silently empty since the native rewrite, watching a log the old Python server used to write).
- **First-run download progress** — the menu shows a live percentage while the speech model downloads, then a clear "compiling for the Neural Engine" message. If a model fails to load, a banner explains why with **Retry** and **Copy Diagnostics** buttons.
- **Copy Diagnostics** — a button in **Server & Logs** copies a support-ready report (app/macOS versions, permission states, model/cache status, free disk space, recent log lines) to the clipboard.
- **More reliable Codex replies** — spoken replies on Codex CLI are now matched to your dictated turn by content, so a parallel or typed turn can't steal or silence the reply you meant to hear.
- **Voice-download hardening** — alternative Kokoro voices (Bella, Michael, Siwis, …) reject a bad server response instead of caching an error page in place of the voice.

## 1.5.1

- **Auto-focus any installed app** — the **Automation** dropdown now offers a searchable list of *every* app installed on your Mac (Word, WhatsApp, Slack, …), alongside the curated dev/terminal favorites and a Custom entry. Search it by name and pin dictation to whichever app you like.
- **Snappier menu** — fixed a 3–4 second freeze when opening the menu bar popover. A synchronous "launch at login" status check (an XPC call to `launchservicesd`) was blocking the main thread on every open; it now runs off-main.
- **Response mode** — a new **Response** control in Voice Settings (beside Style) chooses *when* replies are spoken: **when Voice** (dictated turns only — the default, unchanged) or **Always**. Per-project override via `OW_TTS_RESPONSE`.
- **Automation polish** — "with return" is grouped under auto-focus, and the behavior hint now reflects your exact auto-focus / with-return / auto-submit combination.
- **In-app help** — a hover **ⓘ** on every section explains what it does, and the Hook setup instructions are corrected to document both hooks (Stop + UserPromptSubmit).
- **Menu tidy** — the auto-focus card is now **App Focus Automation**, the platform/setup card is **Setup TTS for** (with Volume tucked inside), and all section titles share one consistent weight.

## 1.5.0

- **Fully native, no Python** — speech-to-text (WhisperKit) and text-to-speech (FluidAudio Kokoro) run in-process on the Apple Neural Engine. The Python server, virtualenv, and `setup.sh` are gone, so install is just "drag to Applications," cold start is faster, and a whole class of dependency-drift failures disappears.
- **In-app streaming playback + instant barge-in** — replies start speaking after the first sentence and play gaplessly; saying "hold on" (or starting a new turn) stops audio *and* cancels in-flight synthesis in-process, freeing the Neural Engine immediately.
- **Tagless voice mode** — no more `[VOICE:]` tag in `CLAUDE.md`. The app fingerprints each dictation and a `UserPromptSubmit` hook routes the spoken reply to the session you actually dictated into; only dictated turns are spoken.
- **Warm redesign** — the menu bar item and transcription overlay now match [openwhisperer.com](https://openwhisperer.com): a warm cream/gold palette with a Fraunces serif wordmark, in full light **and** dark mode.
- **WhisperKit 1.0** — the speech-to-text engine is updated to the 1.0 stable release.
- **Reliability hardening** — generation-guarded TTS cancellation, a request body-size cap and surfaced bind-failure on the loopback TTS server, the "Speaking…" lock now clears if the output device drops mid-reply, and a uniform voice-turn freshness window so dictating then pausing before submit still speaks.
- **Garbled-speech fix on Apple Silicon** — on some chips (notably M3 / macOS 15) a strided CoreML array was mis-read, producing fluent-but-*wrong*, "foreign-sounding" speech regardless of the text; updated to the upstream fix so synthesis is correct across Apple Silicon generations.
- **Delete downloaded models** — a maintenance button in **Server & Logs** clears the STT/TTS model caches after a confirmation that shows how much space it frees; the models re-download automatically on next use.
