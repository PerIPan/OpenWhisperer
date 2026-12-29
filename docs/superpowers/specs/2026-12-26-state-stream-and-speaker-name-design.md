# The stream of state changes, and who speaks: design

Status: for the owner to read. Nothing is built, nothing was run. Four readers mapped the code, three
designers wrote a design each, three reviewers attacked them; this is what is left. A last reader
then checked it against the code: two facts and eight places where it disagreed with itself are
corrected below, and what a builder would still have asked is answered where it belongs.

File and line numbers are `main` at 9b2a5b8 and hcGUI's `main` at 723490f. They move when 2.2.1 is
merged. Short names: SRV = `TTSHTTPServer.swift`, DM = `DictationManager.swift`,
PC = `TTSPlaybackController.swift`, TO = `TranscriptionOverlay.swift` (in `app/Sources/OpenWhisperer`),
Kit = `app/Sources/OpenWhispererKit`, HT = `app/Tests/HookTests`, H = hcGUI's `hcgui.py`.

## What was asked

The owner, 26 Dec 2026, on two of five proposals (2: "A stream of state changes in place of hcGUI
asking once a second and looking into the dictation folder 20 times a second"; 5: "Who speaks, shown
in the overlay, so it need not be said aloud"):

> 2, 5 are interesting, can you go deep? Name is shown in Overlay, only if hcGUI is used, yet keep it
> a standard feature for other integrations. maybe the voice stillsays it for now

hcGUI's own session, on the same two:

> Your stream of state changes, yes: one GET that stays open and sends a line per change (recording
> started, note written with hash, time and target, typed in full or dropped, speaking, muted).
>
> Only if you like it: a field "source" in play, shown in the overlay, so that who speaks need not be
> said.

## In short

- **Who speaks:** `POST /v1/audio/play` takes one more optional field, `from`. While that text is read
  aloud, the overlay shows "From atlas" under the wave, at the same 180 x 44. No field, no name. The
  voice goes on saying it.
- **The stream:** one new call, `GET /v1/events`, stays open and sends what `GET /v1/state` answers, as
  one line, at each change. No timer, no key, no new file.
- **What the owner will notice:** the name, at once. Of the stream, little: hcGUI stops asking 60 times
  and looking 1,200 times a minute, and marks its terminal about 25 ms earlier. **It does not cure the
  answers that stay silent** when Auto-Submit is faster than a label on another machine. Only hcGUI's
  wish (a), Enter that waits, does.
- **When:** the name first, the stream second, both in the release after 2.2.1.

## Intent and goals

Another program on the Mac should learn what Open Whisperer does when it happens, without asking all
the time, and a reply should show whose it is. So: while nothing happens the app does nothing for a
reader, and the reader only waits on one open connection (and connects again once a minute); the last
line read is always the whole truth; a name on screen is always that of the
text being read; and any program can use both, hcGUI gets nothing of its own.

**Not goals:** wishes (a) acknowledge before Enter, (c) what became of a text, (d) downloading a voice
ahead; dropping the spoken "From <name>: "; names from the `speak` tool or Pi; a switch in Settings.

**It has failed, even if it works, when** it costs battery while nothing happens (owner: "keep the
process light"); hcGUI becomes slower in any case where it works today, or deaf while the app itself
still works (one narrow case is accepted: C3 in the table below); the stream tells another
account on the Mac what was said, or a way to guess it; a name makes the overlay jump, hides a message,
or hides that the microphone is open.

## What binds this design

From the contract: the server listens on the Mac itself only and refuses every `Origin`. The eight keys
of `/v1/state` stay; one may be added. The note is written before the first character, and `target` is
right once it is there. `play` answers an id, `stop` ends one text. Text is never logged, only its length.

From AGENTS.md, "don't undo": `recording` is never set at an ending of a dictation, `publishDictating()`
is its only writer (DM:328). The target is stored before the note, in the same step (DM:1438, DM:1443).
`stop(id:)` never goes through `bargeIn()`, and calls to the player keep their order (DM:1386). The
player's clip handler calls neither the engine nor the player. On glass every mark has its own plate, and
ink on it is tested at 4.5:1. The overlay never takes the keyboard; Wave's height follows its content.
The speaking wave gets no more frames a second. And from the branch `hcgui-row` (2.2.1, not in `main`
yet): the Integrations light is read, never watched.

## The three designs, and the pick

| | How | Gains | Costs |
| --- | --- | --- | --- |
| A, lightest | `/v1/state?after=<n>` answers at the next change; name in the badge | least code | a caller that is not held spins; bare name reads as a state |
| B, contract first | `GET /v1/events`, a line per change, with hash and key file; name under the wave | rests completely; clear refusals | key file, folder watch, wave under half as high |
| C, cannot lie | `/v1/state` with a header stays open, also a line every 5 s; name in all styles | no secret in it; says "not known" | a timer for hours; the ninth reader is misled |

**The pick is B's shape, without its key, its hash and its folder watch.** It is a true stream, the
only one in which the app rests completely (no timer; the reader connects again once a minute), and a
refusal can't be mistaken for an answer.

- From A: `submits` and `focus` alone send no line. A signal says only "look again"; the server compares.
- From C: no hash (so no key is needed), `typed` with "not known", a fixed header that a foreign web page
  can't send, a name set where the queue changes, a line of fixed height.
- From the attacks: refuse `Sec-Fetch-Site`; `noDelay`; one line for target and dictation; drop
  invisible letters; the folder look stops only while the connection is open.
- New here: at most one line under way per reader, so no limit for slow ones is needed; and the wave
  keeps three quarters of its height, because the name uses the row's empty margin.

## Part 1: the stream

### The call

```
$ curl -N -H 'X-OpenWhisperer-Events: 1' http://localhost:8000/v1/events
{"app":"OpenWhisperer","dictation":null,"focus":null,"muted":false,"recording":false,"speaking":false,"submits":true,"target":null,"version":"…"}
```

`200 OK`, `Content-Type: application/x-ndjson`, `Cache-Control: no-store`, `Connection: close`, no
length: the body ends when the connection ends. One JSON object per line, about 220 bytes. The first
line comes at once. A dictation with Auto-Submit and its spoken answer ("…": the other keys, as before;
a real line always has all nine):

```
{… "recording":true …}                          the microphone is open
{… "dictation":{"at":1798294221482,"enter":true,"typed":null},"target":"bundleid:com.mitchellh.ghostty" …}
{… "dictation":{… "typed":true} …}              the text is in; Enter is next
{… "recording":false …}                         over
{… "speaking":true …}                           a text is queued
{… "speaking":false …}                          the last one is over
```

**Every line is what `GET /v1/state` would answer at that moment.** So `/v1/state` gains the same one
key, `dictation`: null until a note was written in this run of the app, then the newest one:
- `at`: when its note was written, in milliseconds since 1970. A new `at` is a new dictation.
- `enter`: the app plans to press Enter after this text. A plan: the target may not come to the front.
  `submits` is only the setting, and is wrong when Enter is held because the end is missing (DM:1136).
- `typed`: null, not known (yet); true, the whole text was handed over (macOS does not always tell
  whether the other app took it); false, not all of it, and its note is removed.

**The hash hcGUI asked for is not in the line.** The notes lie in a folder only its owner can open
(`voice_turns`, 0700). The port answers every account on the Mac, and the hash of a short sentence can be
guessed. The line says that there is a new note; the reader looks into the folder once.

### What is promised

- The note is on disk before the line with its `at` is sent. `target` belongs to a dictation in the line
  where its `at` first appears. Just before that line (the target is stored first, DM:1438, the note is
  written next, DM:1443) a line or a `/v1/state` can show the new target beside the older `at`.
- That line is handed to the connection 50 ms before Enter in the usual case (DM:1483). Not a promise:
  it leaves later while the server's queue checks the language of a long text, or while the reader's
  line before it is still under way. And it is not promised to be read by then: typing waits for nobody.
- `recording:false` never comes with its dictation missing. If `recording` went true and false and
  `dictation` is not null and the same as before, nothing was typed (a bare trigger word such
  as "send" still presses Enter). With `dictation` null nothing follows from it: a note that could not
  be written leaves it null while the text is typed all the same (DM:1453).
- Whoever reads a line and then asks `/v1/state` sees that state or a newer one.
- Changes that fall together make one line. A value that goes there and back at once may make none.
- `submits`, `focus` and a settings file changed by hand are right in every line, but send none by
  themselves.
- The order of `speaking` against the dictation is not promised: they come from two places.

### Inside the app

Whoever changes a value stores it as today, then posts one empty notification, "state changed". The
server hears it, hops to its own queue, and stops there when nobody reads. Else it builds the state as
`/v1/state` does (SRV:265-276) and sends it to each reader whose last line was different.

| Value | Where the signal goes | Thread |
| --- | --- | --- |
| recording | `publishDictating()`, after the lock is written (DM:332) | main |
| dictation, target | `insertText`, right after `voiceTurns.record` (DM:1443) | main |
| typed | first line of `wrappedCompletion` (DM:1464), if a note was written | main |
| speaking | `didSet` of `queue`, after its mirror (PC:20-25): every change passes it | player |
| muted | end of `setRepliesMuted` (DM:433), its only writer | main |

- When the note can't be written (DM:1453), `dictation` becomes null, so that the new target is not
  taken for an older note's. Typing goes on, as today.
- `dictation` and `target` stay two values, each behind its own lock. `publishTarget()` stays the only
  writer of the target, in its place before the note (`DictationInsertChecks.swift:89-101` does not
  change). `dictation` gets one writer of its own, called right after the note is written and once more
  in `wrappedCompletion`.
- **No value is carried, only "look again".** So a line can't be older than the state, and a signal too
  many sends nothing. `state()` must read `recording`, then `dictation`, then `target`: in that order a
  short dictation can't look dropped, and a new `at` never comes with an old target. A test holds it.
- **`StateReaders`** (Kit, new, knows no sockets): who reads, what each got last, whether a line is still
  under way. While one is, changes wait and go out together in the next. A reader that never reads costs
  one line of memory and its place.
- **SRV:** a case in `route` (SRV:173); the head and the first line in one write; the open connections in
  a dictionary used on the queue only, as `wavClients` is (SRV:286); a standing receive that sees a
  reader leave, as `dropWavWhenGone` has (SRV:322-332); the 300 s limit (SRV:118) as a work item that
  only this call cancels; `noDelay` on the listener (SRV:44), so that no line waits for the one before.
- **`stop()`** (SRV:72-75) closes the readers through `queue.async` with a strong reference, because the
  manager lets go of the server at once (`ServerManager.swift:191-192`), and later requests are refused.
- **"hcGUI connected"** (2.2.1, branch `hcgui-row`) counts a call in the last 10 s. An open stream that
  names a known program must count too, or the light goes out just when hcGUI is connected best. That
  branch keeps one time per known program; it gains a count of the program's open streams, and the light
  is green when that count is above zero or a call came in the last 10 s. Its check that the
  `User-Agent` goes to `note(userAgent:)` and nowhere else is widened by this one use.

### Limits and refusals

In this order. What a browser sends is from the Fetch standard; no browser was tried.
(Three browsers were tried on 28 Dec 2026; AGENTS.md has the result.)

| Request | Answer |
| --- | --- |
| `Origin` header: fetch with CORS, EventSource, WebSocket, every POST of a page | 403, as today (SRV:167) |
| foreign `Host`: a page whose own name was pointed at 127.0.0.1 | 403, as today |
| `Sec-Fetch-Site` header: any page in a browser, also one from this very address (`python3 -m http.server` uses port 8000 too), and an address typed there | 403, new, on every GET: `/v1/events`, `/v1/state`, `/v1/models` |
| no `X-OpenWhisperer-Events: 1`: img, script, link, iframe, video, form GET, `window.open`, no-cors fetch; none of them can send it | 400, naming the header |
| a 17th reader | 503 with the reason; never an answer that looks like success |

A page from this very address can read `/v1/state` today; the new refusal closes that too. It is a build
step of its own (step 4), wanted with or without the stream. The POST calls (`/mcp`, `play`, `speech`,
`stop`) do not refuse `Sec-Fetch-Site`: a browser sends `Origin` with every POST of a page, and that is
refused already; and whether the agents' own clients (Node's fetch, an MCP client built on a browser
engine) send `Sec-Fetch` headers was not checked. Before `/v1/models` refuses it, the hooks and Pi's
extension are read for what they send there. Our own header is asked for from the first day: later it
would break readers.

Stopping the server, a changed port, a listener that died, quitting: the connection ends, without a
goodbye line. Sleep: a connection inside the Mac should survive it; not checked, the reader's rule covers
it. `--serve-tts`: the same call; only `speaking` ever sends a line there.

### Rules for a reader (they go into the README)

1. Only the last line counts. Look at the time in `dictation`, in every line.
2. Ignore keys you do not know, and skip a line without `app`: it is something newer.
3. No line for a minute: connect again. The connection ended: wait a second, read `tts_port`, connect.
4. Anything but 200: ask `/v1/state` as before, and try the stream again in a minute.
5. `recording:true` alone can be a shortcut (Ctrl+C with Ctrl as the key). Wait 0.2 s before showing it.
6. When the answer of another call contradicts the last line (hcGUI asks `/v1/state` before each `play`),
   connect again.

### What it costs

Counted from the code, not measured.
- **No reader:** about a dozen signals for a dictation and its answer, each one hop and one check.
- **One reader at rest:** one open socket, and one new connection a minute by rule 3 (the app accepts it,
  reads four small files and sends one line). No timer, no watch.
- **Per signal, with a reader:** what one `/v1/state` costs today. A dictation and its answer: six lines.

## Part 2: who speaks

### The wire

```
$ curl -d '{"input":"The tests pass.","voice":"pocket:vera","from":"atlas"}' http://localhost:8000/v1/audio/play
{"status":"accepted","id":"…"}
```

`from`, because the overlay shows "From atlas" and hcGUI's voice says "From atlas". The answers do not
change, and the text is read aloud whatever is in `from`.

Not taken from the `speak` tool or Pi's tool: the model would invent a name, and names would appear
without hcGUI. Ignored in `/v1/audio/speech`: its caller plays the sound.

Cleaned in the Kit (`SpeakerName`, new, tested by a table):
- Kept: letters and digits of any script, two accents in a row at most, and the signs of ASCII except
  the colon ("api/v2" and "C++" stay whole).
- Invisible characters and direction marks are removed. All else (emoji, colon, line breaks) becomes a
  space, and several spaces one.
- 32 characters at most, the last one "…" when it was longer. Only the first 256 code points are read.
- No letter and no digit left, or not a string: no name.

### Inside the app

`SpeechRequest` reads it (Kit `LoopbackRequest.swift:32-38`), `ReplyQueue.Item` carries it
(`ReplyQueue.swift:11-15`, `add` at 42, default none), `play` passes it on (SRV:204, PC:69). The name of
the current text is handed to `TTSPlaybackState` in the `didSet` of `queue` (PC:20-25), beside the mirror.
It can't be tied to `isPlaying`: that stays true between two texts, and the first name would stay up over
the second. The overlay mirrors it as it mirrors `isPlaying` (TO:1044-1053), once per text.

### What the overlay shows

"From " and the name: one line, Outfit 11, in ink, on the text plate (0.90; solid with Increase Contrast;
none on Theme colour, whose face is that colour). Drawn with `Text(verbatim:)`, so nothing in it becomes
a link. **The window keeps its size.** While a name is shown, the row's margins go from 8 to 4 pt:
4 + wave 21 + 1 + line 14 + 4 = 44. Both heights are fixed and the line is clipped, so no script and no
accent can push the window. The badge does not change, and the wave keeps its width. The plate: 6 pt
of padding left and right, the corner radius of the dictated text's plate, its left edge on the wave's.
The wave's slot at 180 is 132 pt (TO:53, TO:1504-1516), so the words have 120.

At 180 x 44 (`(S)` is the speaker sign, `[ ]` the plate):

```
at rest                          read aloud, no name (as today)
+----------------------------+   +----------------------------+
| (.)  . . . . . . . . . . . |   | (S)  |‖||‖|‖‖||‖|‖||‖‖|‖|  |
+----------------------------+   +----------------------------+

read aloud, from "atlas"         a name that is too long for 180
+----------------------------+   +----------------------------+
| (S)  ı|ıı|ı||ıı|ı|ıı||ı|ı  |   | (S)  ı|ıı|ı||ıı|ı|ıı||ı|ı  |
|      [From atlas]          |   |      [From release-notes-…]|
+----------------------------+   +----------------------------+
```

From 280 wide, and with a dictation kept:

```
+---------------------------------------------+
| (S) Speaking    ı|ıı|ı||ıı|ı|ıı||ı|ıı|ı||ı  |
|                 [From Product owner]        |
|  Run the tests again and tell me what fails.|
+---------------------------------------------+
```

LED Bars, Graph, Curtain: no name, all as today. They show no words now, not even the app's own warnings
(those read ERROR or LOADING, TO:1683), and dictated text is shown in Wave only as well. Question 3.

```
|  | ||| || | |||| || | ||   |
```

- **Room at 180:** 120 pt. "From openwhisperer" takes 101 pt, "From safetyroutes-talk" 112 (computed from
  the font). A longer name is cut with "…". Tooltip and VoiceOver have it in full: "Speaking, from atlas"; with another badge (the ear of
  Hands-Free, Transcribing) they say what they say today, then ", from atlas".
- **The wave:** its highest bar goes from 24.7 to 18 pt, three quarters (computed). In B it was 9.5. No
  extra frames; one more still line on the glass while the wave moves was not measured.

**When it shows** (one tested function in the Kit, in a new file `OverlaySpeaker.swift`;
`OverlayPresence.swift` is left alone, the branch `settings-defaults` changes it): a named text is being
read, nothing is recorded, and no message stands in the wave's place.
- It comes with "Speaking…", just before the first sound, and goes when that text ends. If none of its
  sentences can be said, it shows for a moment, as "Speaking" does today.
- Several texts: each brings its own name; one without a name gives the wave its full height back.
- The trigger key: the recording has the row. After Ctrl+C the reply goes on, and the name is back.
- A new dictation or Mute: gone at once. One text stopped by its id: the next one's name, or none.
- Hands-Free: the ear stays, since the microphone is open; the name stands beside it. The empty pause bar
  at the row's bottom edge (TO:1519) is not drawn meanwhile: it counts only during a recording.
- "Show only while active": in with the overlay; out 1.5 s before it, when the reading ends.

### Never done with a caller's name

- **Never logged, stored or put into Diagnostics.** It is gone with its text. In Swift it is `callerName`
  (`speaker` is taken: `TTSVoiceRouter.speaker(for:)` gives a voice); `callerName`, `item` and `request`
  join the words no log call may hold (HT `TranscriptLogChecks.swift:53`).
- **Never passed on:** not in `/v1/state`, not in the stream. Another account could read it there.
- **Never read aloud by the app.** Only `input` is.
- **Never taken for the app's words:** "From " is always the app's; a name never stands alone, holds no
  colon and no warning sign, and never shares the row with a message.
- **Never made up.** Without `from` nothing is shown. "hcGUI" from the `User-Agent` never stands in: it
  says which program calls, not which agent speaks.

The app can't check a name. At worst a program on the Mac shows "From " and 32 characters of its choice
while its own text is read aloud; it can have the same words said aloud today.

### The words (README)

- **Who speaks is shown in the overlay.** While a text is read aloud, "From" and a name stand under the
  wave. Shown only when the program that sent the text gives a name. With Wave only.
- `from` is optional: the name of who speaks, 32 characters at most. Shown in the overlay while that text
  is read aloud, never spoken, stored or logged.
- Every account on the Mac reaches these calls, and sees when something is dictated, into which app, and
  about how long it is. The words and their fingerprint are in none of the answers.

"hcGUI does" is added only once a released hcGUI sends it. README:62 wrongly says that `/v1/state` tells
"the voice"; that is corrected in step 5, where the keys printed at README:510 become nine.

## How a caller knows what the app can do

- **The stream:** ask for it. This version answers 200 (or 503 when full). 2.2.0, and 2.2.1 as planned,
  answer 404 (SRV:253); so does 2.1.2, where `/v1/state` is a 404 too. No version is compared.
- **The name:** always send it. An older app ignores `from` and reads the text aloud
  (`LoopbackRequest.swift:32-38`). That a name was *seen* is not told, because it can't be: the text may
  wait behind 32 others, and the overlay can be switched off meanwhile.

## What hcGUI changes (for its own session)

**With the name** (every version of Open Whisperer takes it)
1. `play` gets the name as `from` (H:5378); `say` passes it in both its calls (H:5886, H:5890).
2. Always sent, also for the shown terminal and for `p` (H:5864). Today `who` is empty for the shown one
   (H:5836): the name for the field and the name for the voice become two things. Which name `p` sends
   (`again()` has no group at hand, H:5851-5864) and what an agent without a name sends are hcGUI's to
   settle. The rule that keeps eye and ear together: `from` is what the voice says or would say,
   "another agent" (H:5838) included; nothing to say, no `from`.
3. **As it is: the voice goes on saying "From <name>: "** where it does today (H:5840).

**With the stream**
4. A third thread that only reads: connect with the header and `User-Agent: hcGUI`, a socket timeout of
   60 s, `readline`. The first line must name the app. Each line sets `self.now`.
5. **The stream is a bell.** While it is open, every line wakes `listen` in place of the 0.05 s wait
   (H:5562). It draws the sidebar's sign as today (`show_sign`, H:5561) and looks into the folder
   (`newest()`) only when `at` is new. It asks no state. Besides the bell `listen` still wakes by itself,
   to see that voice was switched off or the window closed (H:5535-5542); how often is hcGUI's to settle:
   0.25 s is the pace `follow` has already (H:5715).
6. **Only while the connection is open.** Refused, ended, 404 or 503: exactly today's way, at once.
7. `typed_into` (H:5607) and `recording` (H:5633) read `self.now` while the stream is open.
8. `dictation.enter` in place of `submits` (H:5652, H:5671) when the key is there; `submits` when it is
   not (2.2.0, 2.2.1). `VoiceState` (H:5325-5335) gains the fields. It repairs a case that is silent
   today: Enter was held, the sentence was finished by hand, and the label still asked for the exact words.
9. "listening" shows after 0.2 s, or each Ctrl+C flashes it.
10. Voice off or window closed: end the blocked read by shutting the socket down from another thread. Not
    tried; Python's source supports it. A thread must end within 10 s: that test
    (`tests/test_hcgui.py:11898-11904`) covers `listen` only today and must cover the reading thread.
11. The state asked before each `play` (H:5877) is compared with the last line; when they differ, connect
    again (rule 6).

**Stays:** the state asked before each play (H:5877), which proves who has the port, and the look every
0.25 s whether a waiting dictation's note is still there (H:5723): it also tells that a hook on this Mac
took the prompt. The app looks for that itself (once a second, 90 s at most, DM:1316-1336) but reports
it nowhere.

**The race stays.** Enter comes 59 ms after the note for 48 characters, 80 ms for 160 (typed in pieces, by
the code's constants). A label takes 50 to 300 ms on another machine (hcGUI's figure). The stream saves
0 to 50 ms and one state call.

## Room for the three wishes not built

- **(a) Enter that waits:** at DM:1481-1485, 500 ms at most. The hash in the acknowledgement comes from the
  note's name. Who may ask for the wait must be shown through that same folder, not by an open connection:
  otherwise any account could slow down every Enter. `enter` already says that one is due.
- **(c) What became of a text:** asked by its id, never a list of ids: an id is all it takes to stop a text.
  The same `didSet` sees every id that leaves; it needs a reason and a short memory.
- **(d) A voice ahead:** a call that does what choosing a voice in Settings does (`ServerManager.swift:201`).
- **Dropping the spoken name:** only the app knows, and only at that moment, whether the line is on screen.
  So hcGUI would send the text without it, and ask the app to say "From atlas." itself when it is not. The
  name in a field of its own, carried to the text's turn, is what that needs.

## Tests

- **Kit:** `SpeakerName` (long, empty, emoji, line break, direction marks, stacked accents, U+3164, "Not
  typed: x", "api/v2", a number); a bad `from` never refuses the text; the queue carries the name; when the
  name shows, every pairing; `StateReport` with nine keys word for word; `StateReaders`: a reader that joins
  gets the state, no change sends nothing, changes during a send go out as one, the 17th is refused, a
  leaving one frees its place; who is refused, with and without each header.
- **Source checks (HookTests):** each signal after its value is stored; the reading order in `state()`;
  target, note, dictation in one step; only the events case cancels the 300 s limit; `stop()` closes the
  readers; no timer for the stream; the name set in `queue`'s `didSet` only; the longer log rule.
- **By hand on the build Mac:** the packaged app (`build-dmg.sh`; under `swift run` the speech program is
  not there and nothing is spoken, `ServeTTSMode.swift:16-18`) with `--serve-tts` on a spare port, and two
  curls: refused without the header, the first line, `speaking` around a text, the connection's end when
  the server stops.
- **Pictures:** first two, for question 1: "atlas" at 180 in both layouts (the name in the row; a line
  under the full wave). Then, of the chosen one, five: "atlas" at 180; 32 letters at 180; 320 wide with a
  kept dictation; Hands-Free with a name; Theme colour with a name. The count in the README and in
  AGENTS.md (25 today) follows.
- **Only the owner's laptop:** the lower wave and the line on real glass, their cost while a reply plays,
  Ctrl+C, one dictation with the curl above open, sleep and wake, hcGUI as a whole, one page in Safari and
  one in Chrome that tries.

## Build steps

Each is one review and leaves the app working.
1. **Name, Kit.** `SpeakerName.swift`, `OverlaySpeaker.swift` (when the name shows),
   `LoopbackRequest.swift`, `ReplyQueue.swift`, tests.
2. **Name, drawn.** TO, `OverlaySnapshotMode.swift`: both layouts at 180 as pictures. **Stop: the owner
   looks** (question 1). Then the five scenes of the chosen one.
3. **Name, wired.** SRV (play), PC, `TTSPlaybackState.swift`, `TranscriptLogChecks.swift`, README, AGENTS.md.
   The name is complete here and can ship alone.
4. **Browsers refused on every GET.** SRV (`Sec-Fetch-Site`), `LoopbackRequest.swift`, tests, AGENTS.md.
   Wanted with or without the stream: it closes a hole that exists today.
5. **`dictation` in `/v1/state`.** `StateReport.swift`, DM, SRV (`state()`), `StateReportChecks.swift`,
   `DictationInsertChecks.swift`, README, AGENTS.md.
6. **The readers, Kit.** `StateReaders.swift` and its tests. Nothing uses it yet.
7. **`GET /v1/events`.** SRV, the signals in DM and PC, `Integration.swift` and its board (an open stream
   counts, and its help text says so), `TTSServerTimeoutChecks.swift`, a new check file, README with the
   rules, AGENTS.md.
8. **hcGUI**, in its own repository: 1 to 3 after step 3, the rest after step 7.

**Not in 2.2.1; the release after it.** Three of its four tracks change `TranscriptionOverlay.swift`, the
fourth the server; its glass has not been seen on a display; and `from`, `dictation` and `/v1/events` are
promises that can't be taken back. To undo before a release: revert. After it: they stay.

## Findings of the attacks

S = security, C = cost, F = fit; the number is the reviewer's own. Letters in brackets: which design.

| Finding | |
| --- | --- |
| S1, S2, F9, F10: the key shows in curl's arguments, goes to whoever holds the port, and is one more file; "names are shown" is not true (B) | closed: no key file, and nothing says that a name was shown |
| S3: the hash outlives its note (B) | closed: no hash in the line |
| S4, C5, F5: with all places taken, hcGUI is slower than today without knowing it (C) | closed: 503 when full; today's way unless the connection is open |
| S5, C1, C2, F1, F2: the waiting call spins without a pause, in the sample too, is the heaviest at rest, and a plain GET can swallow a change (A) | closed: no waiting call; rules 3 and 4 name the pauses; one open socket; a plain GET changes nothing |
| S6: a page from the server's own address can read (A, C) | closed on every GET (`/v1/events`, `/v1/state`, `/v1/models`), as a step of its own. Narrowed: the reviewer asked for every call; the POST calls rely on the `Origin` refusal, which every POST of a page meets. No browser tried |
| S7, F7: a bare name can be the app's own words (A) | closed: "From ", under the wave, no colon, no emoji |
| S8, F6: a name hides the ear; none while transcribing (A) | closed: the badge never changes for a name, and the name shows in both |
| S9, C8: names that are invisible, spill over (all) or resize the overlay (B) | closed: such characters removed, two accents, fixed heights, clipped |
| S10: the log rule misses the whole item (all) | closed: `callerName`, `item` and `request` join it |
| S11: other accounts learn a text's length from the timing (A, C) | accepted: how long a recording lasts tells about as much today; the README says so |
| S12: wishes (a) and (c) as sketched can be abused (A, C) | closed: the folder as proof; asked by id, no list |
| S13: Markdown in a name (all) | closed: `Text(verbatim:)` |
| C3: a dead stream is never noticed (B) | closed: rules 3 and 6. Accepted: a connection that is open but dead leaves a reader deaf for a minute at most. Only a fault inside the app can make one: when the app quits or crashes, macOS ends the connection at once |
| C4, F11, C7: the line every 5 s (C) and the folder watch (B, C) are not worth it | closed: neither is built |
| C6: the line that matters can be held back (C; B in part) | closed: target and dictation in one line, `noDelay`, head and first line in one write |
| C9: the wave jumps sideways (A) | closed: its width stays. Accepted: its height steps when a name comes or goes |
| C10: `stop()` leaves calls hanging (A), late ones slip in (B) | closed: strong reference, late ones refused |
| C11: an order that did not happen; C12: "never lost" is not true for there and back (A) | closed: a fixed reading order, tested; the promise says so |
| C13: a stuck reader takes old lines for new (B, C) | closed: one line under way, rule 1. Accepted: what the system already holds is old |
| C14: the server's queue is not slow any more (B, C) | taken: no second queue. Accepted: a line can wait 1 to 2 ms behind the language check of a text, longer behind a very long one |
| C15: an old name for 100 ms after a stop (A, B) | closed: set in the queue's `didSet` |
| C16: hcGUI's `follow` wakes 4 times a second all the same (all) | accepted: only hcGUI can change that |
| F3: whether Enter follows is needed now (A; C has two `submits`) | closed: `enter`; hcGUI step 8 |
| F4: any answer but 200 or 404 leaves hcGUI deaf (B) | closed: rule 4, hcGUI step 6 |
| F8: the cost to the wave is not told plainly (B, C) | closed: 18 pt in place of 9.5; both layouts are drawn before anything is wired, question 1 |
| F12: Ctrl+C flashes hcGUI's sign (A, B) | closed: rule 5, hcGUI step 9 |
| F13, F14: two statements about hcGUI are off; voice can be switched off during the wait (A) | closed: every place is named above; the bell only wakes `listen`, which first asks whether voice is on (H:5535) |
| F15: a note that can't be written (A, C) | closed: `dictation` is null then |
| F16: the filter changes names, the plate lies over the pause bar in other styles, a second sign (C) | closed: ASCII signs stay, Wave only, no second sign |
| F17: authors are not told that keys may be added (A, C) | closed: rule 2. Accepted: a caller that demands exactly eight keys breaks |
| F18: the README sentence is missing; F19: which questions are real (all) | closed: the sentence is above; five questions remain, and question 2 says what "No" means |

## Open questions for the owner

1. **The name in the row, the wave a quarter lower while it shows?** Both ways are drawn as pictures
   before anything is wired: this one, and a second line under the full wave. Recommended: this one. With
   the other the overlay grows and shrinks with every named answer.
2. **Should hcGUI also send the name of the terminal you are looking at?** Recommended: yes, so the overlay
   always says who speaks. "No" shows it only where the voice says "From …" today, and a reply without a
   name then means "the terminal in view".
3. **Do you use LED Bars, Graph or Curtain?** Recommended: names in Wave only, the default style, where all
   words are. If you use another one, the line is drawn there too, on a plate over the bars.
4. **The stream, although it is hardly noticed?** It ends 60 calls and 1,200 folder looks a minute, but not
   the silent answers with Auto-Submit on another machine. Recommended: yes, after the name. "No" drops
   steps 5 to 7; the name (1 to 3) and the refusal of browsers (4) still ship.
5. **When?** Recommended: the release after 2.2.1, for the reasons under "Build steps". The name alone
   (steps 1 to 3) could join 2.2.1 as its last track, once the four tracks are merged, if it is wanted now.
