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
- [ ] review on Opus, each finding traced by a second reader; fixes; an independent check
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
- [ ] the owner looks at the two layouts and at the glass; his word on the version
      (page for his laptop: `http://mmini:8200/`, folder `docs/previews/2026-12-28-name-and-glass`,
      local only; its row is in the laptop ports table)
- [ ] website: the demo's recording wave no longer narrows at its new end (as the app since 2.2.1).
      Made and checked, on the local branch `demo-wave-taper` of the website (074b29d). Auto mode
      blocked its push to the live site's `main`: waits for the owner's yes
- [ ] hcGUI's session is told what it can use (design step 8)
- [ ] before the release, after the owner's word on glass and layout: draw `docs/screenshots` again
      with `scripts/screenshots.sh` (they show 2.2.1's wash and Integrations text), copy them to
      the website (eight copies and the webp), tell the SEO session
- [ ] PR, CI, and at the owner's word: version, tag, DMG, release page, website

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
- Not answered yet: the push of the website's `demo-wave-taper`; the go to publish.

Worktree `overlay-2.3` (from `next-release` at 9b9de18), one builder after the other:
- [ ] the name under the wave as "atlas speaks"; the layout in the row and its switch taken out
- [ ] the wave red while recording and green while speaking, in Wave only; gold left for listening
- [ ] the name in LED Bars too
- [ ] the lines fall faster (Wave and LED Bars), with the numbers before and after

Beside it:
- [ ] the menubar menu read item by item (nobody has clicked it on this Mac: no display), faults
      fixed, and a list of clicks for his laptop
- [ ] the independent check of the first fix round, and what it leaves
- [ ] merge, then the Swift expert's review of the whole change and the app, fixes, a check
- [ ] 2.3.0 in both keys of Info.plist, README "What's New", the pictures drawn again
- [ ] hcGUI's session told: `from` shows as "atlas speaks" from 2.3.0, the stream, `dictation`
- [ ] at his go: tag, DMG, release page, website (changelog, links, pictures, the demo's colours)

## Seen by hcGUI's session in 2.2.1, judged here
- `recording` turns true only once the microphone is open: stays (AGENTS.md's rule for the one
  writer of that value); the stream's first line of a dictation is the same moment.
- `play` answers when the text is queued, and stopping one text starts the next: both by design.
- A short name spoken as its own first line can be skipped as too short: ends when hcGUI stops
  sending the name as a line, which reading `from` makes possible.

## Unresolved questions
- Push the website's `demo-wave-taper` to the live site?
- His go to publish 2.3.0 as Latest, once the review is through.
- "Record Voice & Text" in the menu opens a window that says "In development": leave, hide, reword?
- Is "slightly more see-through" met, seen on the laptop? (No word against it so far.)
