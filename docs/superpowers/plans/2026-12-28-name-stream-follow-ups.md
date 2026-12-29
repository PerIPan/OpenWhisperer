# After 2.2.1: who speaks, the stream, and what was left over

Started 28 Dec 2026, 16:15, as the owner set on 26 Dec ("resume with all the follow-up actions").
The version number is his call: nothing here bumps it, and nothing is released without his word.

## What the owner said after using 2.2.1 on his laptop (28 Dec)
- "glass windows is great, it could be slightly more see-through, but is great"
- Speech Recognition after the update: "no it did not ask, only the 2 standard ones"
- The line "Microphone: … frames per buffer" in the events log: not read yet (told where it is)

## Design
`docs/superpowers/specs/2026-12-26-state-stream-and-speaker-name-design.md`, accepted on 26 Dec
("ok great"). Its build steps 1 to 7 are the tracks below; step 8 is hcGUI's own.
Its five questions, and what is taken until he says otherwise:
1. Which layout for the name: both are drawn as pictures and he looks. Built meanwhile: the
   recommended one (name in the row, the wave a quarter lower, the window keeps its size).
2. hcGUI sends the name of the terminal in view too: hcGUI 1.4.0 already sends `from` with every
   text (its session, 26 Dec). Taken: yes.
3. Names in Wave only. Taken: yes (the recommendation). To ask: does he use another style?
4. The stream: taken yes, after the name. "No" drops steps 5 to 7 before the release.
5. When: the release after 2.2.1. Answered.

## Two lanes, each a worktree under `~/dev/.wt/openwhisperer/`
Lane 1, branch `speaker-name`:
- [x] A1 left-overs and the glass
  - the windows a little more see-through (the wash in `OWSurfaces.swift`; cards and plates carry
    the text and stay), before and after as pictures
  - `--render-windows` and `--render-overlay` at two pixels per point, as `--render-screenshots`
  - `scripts/screenshots.sh`: an unknown theme is refused before any picture is written
  - the unused `init(connected:isOpen:)` of `IntegrationsCard`
  - the README says when hcGUI speaks although Claude Code is connected (both programs' hooks
    installed, a dictated prompt changed by hand); the comment in `SpectrumGate.swift`; the Kit's
    type list in AGENTS.md; what the owner has now seen on a display
- [x] A2 the name: Kit (`SpeakerName`, `OverlaySpeaker`, the request, the queue) and both layouts
      drawn at 180 for the owner (design steps 1 and 2)
- [x] A3 the name wired: `play`, the player, the overlay, the log rule, README, AGENTS.md (step 3)

Lane 2, branch `state-stream`:
- [x] B1 browsers refused on every GET (step 4)
- [x] B2 `dictation` in `/v1/state`, nine keys (step 5); README no longer says "the voice"
- [x] B3 the readers in the Kit (step 6)
- [x] B4 `GET /v1/events` (step 7), tried with the packaged app on a spare port

Then:
- [x] merge both into `next-release` (48a54af; one conflict, in the player's queue: both lines
      kept), build, both test targets, all three picture modes in both glass themes
- [x] review on Opus, each finding traced by a second reader; fixes; an independent check
  - [x] the review (28 Dec): five readers, five second readers. No blocker. 23 findings and 6 more
        from the second readers: 19 confirmed as they stand, 4 in part, none refuted
  - [x] fixes, built in the worktrees `fix-server` and `fix-overlay`, merged as 1599902 and
        2ee8240, and 9b9de18 (the message when typing is not allowed). In code: a `Host` in brackets is
        trusted only as `[::1]` (a page opened from `http://[::]:8000` could read the state in
        Chromium); without Accessibility nothing is posted and `typed` is false (it said true);
        a name with half an emoji beside a text with a backslash no longer costs the text; a name
        is at most 96 code points; a caller after the server is gone is closed at once. The rest
        is words in README and AGENTS.md, and checks that wrong code still passed
  - [x] an independent check of every fix (28 Dec, three readers: code, tests, words). Every fix
        holds. Left by it, built in the worktree `check-fixes`: the message "Not typed: … not
        allowed under Accessibility" names the pane without the list of apps (it is under
        Privacy & Security), and says "Not typed" also when the permission went in the middle of
        a text; six source checks that cheap wrong code still passed; the log check refuses
        harmless names (`now`, `current`, `queue`) and misses `dump(wavs)`; three README sentences
        that say more than holds; a damaged body costs more time than before (1 MB: up to 1.6 s
        on the server's one queue). Two checks of the name's line wait for the overlay work,
        which rewrites their files
  - left as designed: tooltip and VoiceOver say "Listening, from atlas" while Hands-Free listens
    during a reply; ① ² ½ in a name become a space
- [x] the owner looks at the two layouts and at the glass; his word on the version
      (page for his laptop: `http://mmini:8200/`, folder `docs/previews/2026-12-28-name-and-glass`,
      local only; its row is in the laptop ports table)
- [x] website: the demo's recording wave no longer narrows at its new end (as the app since 2.2.1).
      Live since 29 Dec with the site's 2.3.0 update (074b29d)
- [x] hcGUI's session is told what it can use (design step 8), 29 Dec
- [x] `docs/screenshots` drawn again with `scripts/screenshots.sh` from the 2.3.0 build, copied to
      the website (eight copies and the webp), the SEO session told
- [x] PR #67, CI, version, tag, DMG, release page, website: see "2.3.0 is out" at the end

## The owner's answers and new points (28 Dec 2026, evening): this is release 2.3.0
His words, after the page with the pictures: "really nice"; "under the wave, atlas speaks, version
2.3.0"; "I was wondering if the wave lines can be green on speaking, red on recording, cleaner on
what is happening"; "only LED, we are using the other only do the names there as well"; "can we
also get the lines down a bit faster? like they are slow"; "the functions on the rest of the menu
are good enough? have you check if they work?"; "before release get the swift expert to run a
review".

Taken from them:
- Layout B (the name on a line under the full wave), the words "atlas speaks", version 2.3.0.
- Of the other overlay styles he uses only LED Bars: names show in Wave and LED Bars, not in Graph
  and Curtain. (My reading of his sentence; told to him.)
- The glass: no word against the new wash, so it stays at 0.36 and 0.48.
- Not answered yet: the push of the website's `demo-wave-taper`.
- His go, night of 28 to 29 Dec: "you can release when you are done...". So 2.3.0 is published
  once the review he asked for is through and its findings are fixed.

Worktree `overlay-2.3` (from `next-release` at 9b9de18), one builder after the other:
- [x] the name under the wave as "atlas speaks"; the layout in the row and its switch taken out
      (5c5f5b2)
- [x] the wave red while recording and green while speaking, in Wave only; gold left for listening
      (af5542b; the pause bar of Hands-Free is red too, 9b50427 and ce01f57)
- [x] the name in LED Bars too (ce01f57): 46 scenes in `--render-overlay`
- [x] the lines fall faster (Wave and LED Bars), with the numbers before and after (d213313), and a
      reply's wave ends about 0.1 s after its last sound, where it ran on about 0.46 s (23e9dc5).
      All of it calculated, none of it seen. If he still finds them slow: `blockSeconds` (it also
      sets how fast the wave opens), then the speaking wave's own sines
- [x] merged into `next-release` as 54fcb95 (one conflict, the README's `from` bullet: both sides'
      facts kept)

Beside it:
- [x] the menubar menu read item by item (nobody has clicked it on this Mac: no display), faults
      fixed, and a list of clicks for his laptop. 13 points by a first builder, checked by a
      second, who also built: the normal speech model stays loaded while the translation model's
      files are fetched (ae362ba), so an untick during that download gives dictation back at
      once. Merged as 2fba89e (AGENTS.md: both sides' facts kept; 33 window pictures). The click
      list is on the page for his laptop. Left alone, his to decide: "Record Voice & Text", a
      "Stop Speaking" item
- [x] the independent check of the first fix round, and what it leaves (merged, 468fc51)
- [x] Auto Glass is the default theme and first in the list (4fdf492). Asked "auto-glass is the
      default, right?", told it was Light Glass, he said "yes please" (28 Dec). No migration: a
      copy with nothing stored follows the Mac, a picked theme is kept, Light Glass too.
      `--render-overlay` now draws a theme that follows the Mac in both looks, as the two other
      picture modes did
- [x] what lies on the system's glass keeps its window's look (5d1aea7, a51fb1b, merged as
      a8f6dec). Found by the check of Auto Glass: `NSGlassEffectView` can choose light or dark for
      its content from what is behind the window, and only a theme with two palettes shows that.
      The glass's own switch was not seen; it was forced by hand in windows never shown: wrong in
      12 of 12 cases before, right in 12 of 12 after. The independent check could not break it and
      made the test stricter (six plausible mistakes passed the first one)
- [x] the left-over points (seven commits and one from their check, merged as 76ae11e):
      Settings → Dictation's dot and words by the overlay's rule; no dictation into the app's own
      window when the last app has quit ("Not typed: no app to type into."); the two checks of the
      name's line; words (the panes' whole paths, "menu bar", no dashes, Pi and MCP). Left by its
      check for later: the App Focus list offers Open Whisperer itself; "It is in Recent
      Dictations" reads as the app
- [x] the Swift expert's review of the whole change and the app (29 Dec): five readers by area,
      a second reader per area who tried to refute. 21 findings, none critical, none refuted;
      nothing new in 2.3.0 loses or misplaces text. Every finding with both readers' reasons:
      `docs/previews/2026-12-28-name-and-glass/swift-review/findings.md` (local only)
- [x] its fixes, each with an independent check: the translation model's download (an untick could end the app or leave a file that
      no later download could finish; the percent counted files; a model with small files missing
      counted as downloaded); typed keys carried a held modifier; the app's own keys counted as
      "another key"; text and Return could go into the app's own open menu; a microphone with
      three or more channels recorded silence; one `POST /mcp` with the id `-1e309` ended the app;
      two lines of AGENTS.md's contract for other programs.
      Not built: Hands-Free switched on during a reply measures the reply as the room. The narrow
      fix the review proposed was run against the real functions with stand-ins and is worse than
      today in three cases; a better form is written into AGENTS.md as a known gap, to try with a
      microphone first.
      Found by the check of the typing fixes and repaired before the merge (21fa74f): with typed
      keys carrying no modifier, the release poll read "released" for a held trigger; it now asks
      the hardware's state too. That call never returns without a graphical login (measured on
      the build Mac), and had not run on a real Mac when 2.3.0 went out
- not changed in 2.3.0, written into AGENTS.md as known gaps (the second reader: these fixes
  change how the target is judged and need a real Mac first; both are older than 2.2.1, found
  by reading, not reproduced): text and Return can go to Spotlight or another app's open menu
  while the target still counts as the app in front; with an app without a Dock icon in front,
  the text goes to the last app that has one. For a 2.3.1 after the owner's test
- later: the last 100 ms before the key's release (measure first), a race on the player's
  output-change closure, "Delete downloaded models" during the download, the flags after
  untick, dictate and tick within one preparation
- [x] 2.3.0 in both keys of Info.plist, README "What's New", the pictures drawn again
- [x] hcGUI's session told: `from` shows as "atlas speaks" from 2.3.0, the stream, `dictation`
- [x] at his go: tag, DMG, release page, website (changelog, links, pictures, the demo's wave by
      state)

## Seen by hcGUI's session in 2.2.1, judged here
- `recording` turns true only once the microphone is open: stays (AGENTS.md's rule for the one
  writer of that value); the stream's first line of a dictation is the same moment.
- `play` answers when the text is queued, and stopping one text starts the next: both by design.
- A short name spoken as its own first line can be skipped as too short: ends when hcGUI stops
  sending the name as a line, which reading `from` makes possible.

## Pi inside hcGUI (his question, 29 Dec)
"I will be using Pi within hcGUI, do you think it will work?", then: "the Pi will run on the mmini,
hcGUI on the laptop, give the proposal, yes". Read in hcGUI 1.4.0, Pi 1.12.0 and our extension by
two readers and a third who tried to refute them; nothing tried with a live Pi.
- Dictation into Pi works: the words are typed into Ghostty and reach the terminal unchanged.
- Pi on mmini stays silent: our extension reads the note and calls the server on the machine Pi
  runs on, and both are on the laptop. hcGUI's voice is for Claude Code only.
- The proposal (hcGUI reads Pi aloud as it does Claude Code) went to hcGUI's session, which noted
  it for its 1.4.1 and builds nothing until he says. Nothing changes in Open Whisperer for it.
- For later, ours: a prompt dictated while Pi works gets no spoken reply (`before_agent_start`
  does not fire for a steered message; Pi's `input` event does). The reports are in
  `docs/previews/2026-12-28-name-and-glass/pi-in-hcgui/` (local only).

## 2.3.0 is out (29 Dec 2026)
- The owner's go: "you can release when you are done..." (night of 28 to 29 Dec), and on the
  morning of the 29th "release... design looks good".
- PR #67, squashed into main as f66eac1; tag v2.3.0; published as Latest at 07:57 UTC.
- The notes were fact-checked twice against the code (10 of 22 bullets corrected the first time,
  8 sentences the second), and the last commits were read by an independent reviewer.
- The DMG is GitHub's build (`release.yml`, third attempt: the first two were cancelled after
  15 minutes each, "The job was not acquired by Runner of type hosted"). Checked: its sha256
  equals the workflow's, version 2.3.0 in both keys, linked against the macOS 26.2 SDK as 2.2.1
  was, seal valid, hooks and Pi's extension equal to the repository's and unchanged since
  v2.2.1; the released binary drew 158 pictures of its windows and overlay with no fault.
- **A DMG built on the build Mac is not a release build:** it records `sdk 14.0` (the Command
  Line Tools' linker with the swapped SDK), and macOS 26 and later judge an app's look by that
  value. Never upload one to a release.
- Website: live from 70a1a22 (changelog entry word for word as the README, links, pictures, the
  demo's wave by state).
- Not tried anywhere before the release: a real dictation, key, microphone or permission, the
  menu bar app and its menu, the system's glass on a display, motion, VoiceOver, hcGUI, Pi.

## For the owner's laptop, and a 2.3.1 after it
Known gaps left as they are, each written into AGENTS.md with its steps:
- text and Return can go to Spotlight, a launcher or another app's open menu while the target
  still counts as the app in front;
- without App Focus, a dictation into an app without a Dock icon goes to the last app that has
  one;
- up to 0.1 s of sound before the key's release can be missing;
- Hands-Free switched on while a reply plays over the speakers can take the reply for the room.
First things to try: Hold-to-Talk, a long text into a terminal, the trigger pressed again while
it is typed and held for 2 s (the new release poll); Translate to English ticked and unticked
ten times during its download; the menu's 14 clicks.
Small points left by the checks: the App Focus list offers Open Whisperer itself; "It is in
Recent Dictations" reads as the app; `pi/openwhisperer.ts` still says in a comment that Pi has
no MCP; the same infinite-number pattern as the MCP id in `HooksJSON`.

## Unresolved questions
- "Record Voice & Text" in the menu opens a window that says "In development": leave, hide,
  reword? Left as it is for 2.3.0.
- A "Stop Speaking" item in the menu? Not added.
- Dark Glass's red (FF8B80) reads as salmon: stronger? Left.
- Is "slightly more see-through" met, seen on the laptop? (No word against it so far.)
- On the laptop after the release: the glass under Auto Glass over a dark window, the lines'
  fall, the menu's 14 clicks, the log line "Microphone: … frames per buffer".
