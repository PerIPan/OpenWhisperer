import Foundation
import OpenWhispererKit

/// Checks for `HandsFreeKeywords`, `HandsFreeReadiness`, `HandsFreeBlock` and
/// `KeywordSessionFailures` — hands-free's start word, stop phrase and on-device-only rule.
func handsFreeKeywordsFailures() -> [String] {
    var failures: [String] = []
    typealias K = HandsFreeKeywords

    func expect(_ got: K.Keyword?, _ want: K.Keyword?, _ what: String) {
        if got != want { failures.append("HandsFreeKeywords \(what): got \(String(describing: got)), expected \(String(describing: want))") }
    }

    // MARK: normalize + whole-word matching (moved from KeywordDetector, behaviour kept)

    if K.normalize("Initiate.") != "initiate" { failures.append("normalize: case and punctuation not stripped: \(K.normalize("Initiate."))") }
    if K.normalize("Hold on, please!") != "hold on please" { failures.append("normalize: got \(K.normalize("Hold on, please!"))") }
    if !K.containsWholeWord("ok initiate now", "initiate") { failures.append("containsWholeWord: missed a whole word") }
    // #9: no substring matches.
    for near in ["initiating", "reinitiate", "initiated"] where K.containsWholeWord(near, "initiate") {
        failures.append("containsWholeWord: \(near) must not match initiate")
    }
    if !K.containsWholeWord("please hold on", "hold on") { failures.append("containsWholeWord: missed the stop phrase") }
    if K.containsWholeWord("household onions", "hold on") { failures.append("containsWholeWord: stop phrase matched inside words") }
    // An empty keyword matches everything with a bare \b\b pattern — it must match nothing.
    if K.containsWholeWord("anything at all", "") || K.containsWholeWord("anything", "   ") {
        failures.append("containsWholeWord: an empty keyword must never match")
    }
    // Regex metacharacters in a custom start word are literal.
    if K.containsWholeWord("go", "g.") { failures.append("containsWholeWord: keyword not escaped") }

    // MARK: detect — the start word only when allowed; the stop phrase always

    expect(K.detect(in: "initiate", startWord: "initiate", startWordAllowed: true), .start, "start word, allowed")
    expect(K.detect(in: "initiate", startWord: "initiate", startWordAllowed: false), nil, "start word while a reply plays")
    expect(K.detect(in: "hold on", startWord: "initiate", startWordAllowed: false), .stop, "stop phrase while a reply plays")
    expect(K.detect(in: "hold on", startWord: "initiate", startWordAllowed: true), .stop, "stop phrase, start allowed")
    expect(K.detect(in: "nothing here", startWord: "initiate", startWordAllowed: true), nil, "no keyword")
    // THE SHADOWING TRAP: a session's transcript accumulates, so once a reply has said
    // "initiate", every later partial result still holds it. The ignored start word must not
    // hide the stop phrase said after it — the old if/else checked the start word first.
    expect(K.detect(in: "you could initiate the build hold on", startWord: "initiate", startWordAllowed: false),
           .stop, "stop phrase after an ignored start word")
    // Allowed: the start word keeps its old priority.
    expect(K.detect(in: "hold on initiate", startWord: "initiate", startWordAllowed: true), .start, "both, start allowed")
    // Case of the configured start word does not matter (the transcript is lower-cased).
    expect(K.detect(in: "initiate", startWord: "Initiate", startWordAllowed: true), .start, "start word case")

    // MARK: startWordAllowed — off while a reply plays, for the quiet window after, and for
    // any session that was listening before that window closed

    // Gate times are seconds on a monotonic clock (`HandsFreeGate.now`), never `Date`.
    let t0: TimeInterval = 1_000
    let quiet = K.quietAfterReply
    if quiet < 0.5 || quiet > 2 { failures.append("quietAfterReply should be about 1 s, is \(quiet)") }

    func allowed(playing: Bool, ended: TimeInterval?, session: TimeInterval, now: TimeInterval) -> Bool {
        K.startWordAllowed(replyPlaying: playing, replyEndedAt: ended, sessionStartedAt: session, now: now)
    }
    if !allowed(playing: false, ended: nil, session: t0, now: t0 + 5) {
        failures.append("startWordAllowed: no reply ever played — must be allowed")
    }
    if allowed(playing: true, ended: nil, session: t0, now: t0 + 5) {
        failures.append("startWordAllowed: a reply is playing — must be ignored")
    }
    if allowed(playing: true, ended: t0 - 60, session: t0, now: t0 + 5) {
        failures.append("startWordAllowed: a new reply is playing after an old one — must be ignored")
    }
    // The tail: 0.5 s after the reply ended, still ignored even for a fresh session.
    if allowed(playing: false, ended: t0, session: t0 + 0.2, now: t0 + 0.5) {
        failures.append("startWordAllowed: inside the quiet window after a reply — must be ignored")
    }
    // A session that heard the reply stays deaf to the start word after the window too:
    // its transcript may still hold the reply's "initiate".
    if allowed(playing: false, ended: t0, session: t0 - 10, now: t0 + 30) {
        failures.append("startWordAllowed: session began before the reply ended — must be ignored")
    }
    if allowed(playing: false, ended: t0, session: t0 + quiet - 0.01, now: t0 + 30) {
        failures.append("startWordAllowed: session began inside the quiet window — must be ignored")
    }
    // A fresh session after the window: allowed.
    if !allowed(playing: false, ended: t0, session: t0 + quiet, now: t0 + quiet + 0.3) {
        failures.append("startWordAllowed: session began after the quiet window — must be allowed")
    }
    if !allowed(playing: false, ended: t0, session: t0 + quiet + 5, now: t0 + quiet + 6) {
        failures.append("startWordAllowed: long after the reply — must be allowed")
    }

    // MARK: freshSessionAt — when a session that heard the reply must be replaced, so the
    // start word works again about a second after a reply

    func fresh(ended: TimeInterval?, session: TimeInterval?, now: TimeInterval) -> TimeInterval? {
        K.freshSessionAt(replyEndedAt: ended, sessionStartedAt: session, now: now)
    }
    if fresh(ended: nil, session: t0, now: t0 + 5) != nil {
        failures.append("freshSessionAt: no reply ever played — nothing to replace")
    }
    // Reply just ended: check again when the quiet window closes, whatever the session.
    if fresh(ended: t0, session: t0 - 10, now: t0 + 0.1) != t0 + quiet {
        failures.append("freshSessionAt: inside the quiet window — must be due when it closes")
    }
    if fresh(ended: t0, session: nil, now: t0 + 0.1) != t0 + quiet {
        failures.append("freshSessionAt: inside the quiet window, no session yet — still due when it closes")
    }
    // Window closed, but the running session heard the reply: replace it now.
    if fresh(ended: t0, session: t0 - 10, now: t0 + 5) != t0 + 5 {
        failures.append("freshSessionAt: window closed, session heard the reply — must be due now")
    }
    if fresh(ended: t0, session: t0 + quiet - 0.01, now: t0 + 5) != t0 + 5 {
        failures.append("freshSessionAt: session began inside the window — must be due now")
    }
    // Window closed and the session began after it (or none runs): nothing to do.
    if fresh(ended: t0, session: t0 + quiet, now: t0 + 5) != nil {
        failures.append("freshSessionAt: session began after the window — nothing to replace")
    }
    if fresh(ended: t0, session: nil, now: t0 + 5) != nil {
        failures.append("freshSessionAt: no session running after the window — nothing to replace")
    }
    // Agreement with startWordAllowed: whenever a running session is refused only because it
    // began too early, a replacement must be due — or the start word is dead until the 45 s
    // recycle.
    for (session, now) in [(t0 - 10, t0 + 5), (t0 + 0.5, t0 + 3), (t0 + quiet - 0.001, t0 + quiet + 0.001)] {
        let refused = !allowed(playing: false, ended: t0, session: session, now: now)
        if refused && fresh(ended: t0, session: session, now: now) == nil {
            failures.append("freshSessionAt: session at +\(session - t0) refused at +\(now - t0) with no replacement due")
        }
    }

    // MARK: HandsFreeGate — the state `DictationManager` feeds from playback's edges

    typealias G = HandsFreeGate
    do {
        // The whole self-trigger story in order: a session listens, a reply plays and stops,
        // the session that heard it is refused, a replacement is due, the new one is allowed.
        var g = G()
        let session = t0
        if !g.startWordAllowed(sessionStartedAt: session, now: t0 + 1) {
            failures.append("HandsFreeGate: no reply yet — the start word must be allowed")
        }
        g.replyStarted()
        if g.startWordAllowed(sessionStartedAt: session, now: t0 + 2) {
            failures.append("HandsFreeGate: a reply is playing — the start word must be refused")
        }
        if g.freshSessionAt(sessionStartedAt: session, now: t0 + 2) != nil {
            failures.append("HandsFreeGate: no replacement while a reply plays (it would hear the reply too)")
        }
        let ended = t0 + 10
        g.replyStopped(at: ended)
        // THE BUG this guards: playback stopping must stamp the end, or the session that heard
        // the reply is allowed again the moment playback stops.
        if g.quietEnd != ended + quiet {
            failures.append("HandsFreeGate: replyStopped(at:) must open the quiet window at the stop, quietEnd is \(String(describing: g.quietEnd))")
        }
        if g.startWordAllowed(sessionStartedAt: session, now: ended + 0.1) {
            failures.append("HandsFreeGate: just after the reply stopped — the start word must be refused")
        }
        if g.freshSessionAt(sessionStartedAt: session, now: ended + 0.1) != ended + quiet {
            failures.append("HandsFreeGate: inside the quiet window — a replacement is due when it closes")
        }
        let later = ended + quiet + 0.5
        if g.startWordAllowed(sessionStartedAt: session, now: later) {
            failures.append("HandsFreeGate: the session that heard the reply must stay refused after the window")
        }
        if g.freshSessionAt(sessionStartedAt: session, now: later) != later {
            failures.append("HandsFreeGate: the session that heard the reply must be replaced now")
        }
        let replacement = later + 0.3
        if !g.startWordAllowed(sessionStartedAt: replacement, now: replacement + 0.2) {
            failures.append("HandsFreeGate: the replacement session must be allowed")
        }
        if g.freshSessionAt(sessionStartedAt: replacement, now: replacement + 0.2) != nil {
            failures.append("HandsFreeGate: the replacement session must be kept")
        }
        // A second reply refuses the new session again.
        g.replyStarted()
        if g.startWordAllowed(sessionStartedAt: replacement, now: replacement + 5) {
            failures.append("HandsFreeGate: a second reply must refuse the start word again")
        }
        // …and nothing is replaced while it plays, even a session the last window refused.
        if g.freshSessionAt(sessionStartedAt: session, now: replacement + 5) != nil {
            failures.append("HandsFreeGate: no replacement while a second reply plays")
        }
    }
    do {
        // A stop always opens the window, even with no start seen: one second of refusal is
        // the safe side of a missed edge.
        var g = G()
        g.replyStopped(at: t0)
        if g.replyPlaying || g.startWordAllowed(sessionStartedAt: t0 - 5, now: t0 + 0.5) {
            failures.append("HandsFreeGate: a stop without a start must still open the quiet window")
        }
        g.replyStarted()
        g.replyStarted()
        if !g.replyPlaying { failures.append("HandsFreeGate: replyStarted() must be idempotent") }
    }
    do {
        // The clock is monotonic uptime, the one DispatchTime follows; never the wall clock,
        // which can step back (an NTP correction) and keep "initiate" dead until it catches up.
        let a = G.now, b = G.now
        if b < a { failures.append("HandsFreeGate.now went backwards") }
        if abs(a - ProcessInfo.processInfo.systemUptime) > 1 {
            failures.append("HandsFreeGate.now must be ProcessInfo.systemUptime, is \(a)")
        }
    }

    // MARK: KeywordStartRetry — a recognizer that says it is unavailable is tried again, then
    // hands-free stops instead of showing "Listening…" with nothing listening

    typealias S = KeywordStartRetry
    do {
        var r = S()
        for i in 1..<S.limit {
            if r.refused() != S.delay { failures.append("KeywordStartRetry: refusal \(i) of \(S.limit) must retry after \(S.delay) s") }
        }
        if r.refused() != nil { failures.append("KeywordStartRetry: must give up at the limit (\(S.limit))") }
    }
    do {
        var r = S()
        for _ in 1..<S.limit { _ = r.refused() }
        r.started()
        if r.refused() == nil || r.consecutive != 1 {
            failures.append("KeywordStartRetry: a session that started must clear the count")
        }
        r.reset()
        if r.consecutive != 0 { failures.append("KeywordStartRetry: reset() did not clear") }
    }
    if S.delay < 1 || Double(S.limit - 1) * S.delay < 8 {
        failures.append("KeywordStartRetry: a brief outage must not stop hands-free (delay \(S.delay) s, limit \(S.limit))")
    }

    // MARK: HandsFreeReadiness — on-device only, never a server fallback

    typealias R = HandsFreeReadiness
    func ready(_ perm: Bool, _ exists: Bool, _ onDevice: Bool, _ available: Bool) -> R {
        R.evaluate(permissionGranted: perm, recognizerExists: exists,
                   supportsOnDevice: onDevice, recognizerAvailable: available)
    }
    if ready(true, true, true, true) != .ready { failures.append("HandsFreeReadiness: all good should be ready") }
    if ready(false, true, true, true) != .needsPermission { failures.append("HandsFreeReadiness: no permission") }
    if ready(true, false, false, false) != .recognizerUnavailable { failures.append("HandsFreeReadiness: no recognizer") }
    // THE BUG: Apple honours requiresOnDeviceRecognition only while supportsOnDeviceRecognition
    // is true. A recognizer that is available (online) but not on-device must NOT be ready.
    if ready(true, true, false, true) != .needsOnDeviceModel {
        failures.append("HandsFreeReadiness: available but not on-device must need the model, not run")
    }
    if ready(true, true, false, false) != .needsOnDeviceModel {
        failures.append("HandsFreeReadiness: not on-device, not available must need the model")
    }
    if ready(true, true, true, false) != .recognizerUnavailable {
        failures.append("HandsFreeReadiness: on-device but unavailable")
    }
    // Only a missing model is a block the user can fix; the rest are not shown as one.
    if R.ready.block != nil || R.needsPermission.block != nil || R.recognizerUnavailable.block != nil {
        failures.append("HandsFreeReadiness.block: only needsOnDeviceModel is a block")
    }
    if R.needsOnDeviceModel.block != .onDeviceModelMissing {
        failures.append("HandsFreeReadiness.block: needsOnDeviceModel must map to onDeviceModelMissing")
    }

    // MARK: HandsFreeBlock — one fix sentence, shared by every surface

    for block in [HandsFreeBlock.onDeviceModelMissing, .onDeviceRecognitionFailing] {
        if block.overlayText.isEmpty || block.overlayText.count > 48 {
            failures.append("HandsFreeBlock \(block): overlay text must be short (≤ 48), is \(block.overlayText.count)")
        }
        if !block.explanation.hasPrefix("Hands-Free is off") {
            failures.append("HandsFreeBlock \(block): explanation must lead with \"Hands-Free is off\"")
        }
        // Each reason leads into the shared steps in its own words, then the same steps.
        if !block.explanation.hasSuffix(block.fix) {
            failures.append("HandsFreeBlock \(block): explanation must end with its fix")
        }
        if !block.fix.hasSuffix(HandsFreeBlock.modelSteps + ". Then click Check Again.") {
            failures.append("HandsFreeBlock \(block): fix must end with the shared steps and Check Again")
        }
        for needle in ["System Settings", "Keyboard", "Dictation", "English (United States)", "Check Again"]
        where !block.fix.contains(needle) {
            failures.append("HandsFreeBlock \(block): fix must name \(needle)")
        }
        // Same fact, same words: every explanation states the no-fallback promise verbatim.
        if !block.explanation.contains(HandsFreeBlock.noFallback) {
            failures.append("HandsFreeBlock \(block): explanation must carry the no-fallback sentence")
        }
        // The menubar item opens Settings → Dictation, so it ends in an ellipsis (macOS
        // convention for an item that opens a window) and leads like the others.
        if !block.menuTitle.hasPrefix("Hands-Free Off: ") || !block.menuTitle.hasSuffix("…") {
            failures.append("HandsFreeBlock \(block): menu title must read \"Hands-Free Off: …\", is \(block.menuTitle)")
        }
    }
    if HandsFreeBlock.onDeviceModelMissing.menuTitle == HandsFreeBlock.onDeviceRecognitionFailing.menuTitle {
        failures.append("HandsFreeBlock: the two menu titles must read differently")
    }
    if !HandsFreeBlock.noFallback.contains("never sent to Apple") {
        failures.append("HandsFreeBlock.noFallback must say the voice is never sent to Apple")
    }
    // The README repeats it word for word, away from any alternative: "instead" would refer
    // to nothing.
    if HandsFreeBlock.noFallback.contains("instead") {
        failures.append("HandsFreeBlock.noFallback must stand on its own (no \"instead\"): \(HandsFreeBlock.noFallback)")
    }
    // The model is missing → get it; the model is there but failing → fix it.
    if !HandsFreeBlock.onDeviceModelMissing.fix.hasPrefix("To get the model: ") {
        failures.append("HandsFreeBlock.onDeviceModelMissing.fix must lead with \"To get the model: \"")
    }
    if !HandsFreeBlock.onDeviceRecognitionFailing.fix.hasPrefix("To fix this: ") {
        failures.append("HandsFreeBlock.onDeviceRecognitionFailing.fix must lead with \"To fix this: \"")
    }
    if HandsFreeBlock.onDeviceModelMissing.explanation == HandsFreeBlock.onDeviceRecognitionFailing.explanation {
        failures.append("HandsFreeBlock: the two reasons must read differently")
    }

    // MARK: KeywordSessionFailures — a session that keeps failing at once stops hands-free

    typealias F = KeywordSessionFailures
    do {
        var f = F()
        for i in 1..<F.limit where f.sessionFailed(after: 0.1, heardSpeech: false) {
            failures.append("KeywordSessionFailures: gave up after \(i), limit is \(F.limit)")
        }
        if !f.sessionFailed(after: 0.1, heardSpeech: false) {
            failures.append("KeywordSessionFailures: did not give up at the limit")
        }
    }
    do {
        // A session that ran a while, or heard speech, is a normal end, and resets the count.
        var f = F()
        for _ in 1..<F.limit { _ = f.sessionFailed(after: 0.1, heardSpeech: false) }
        if f.sessionFailed(after: F.quickSeconds + 1, heardSpeech: false) { failures.append("KeywordSessionFailures: a long session counted") }
        if f.consecutive != 0 { failures.append("KeywordSessionFailures: a long session must reset the count") }
        for _ in 1..<F.limit { _ = f.sessionFailed(after: 0.1, heardSpeech: false) }
        if f.sessionFailed(after: 0.1, heardSpeech: true) { failures.append("KeywordSessionFailures: a session that heard speech counted") }
        if f.consecutive != 0 { failures.append("KeywordSessionFailures: heard speech must reset the count") }
    }
    do {
        var f = F()
        for _ in 1..<F.limit { _ = f.sessionFailed(after: 0.1, heardSpeech: false) }
        f.reset()
        if f.sessionFailed(after: 0.1, heardSpeech: false) { failures.append("KeywordSessionFailures: reset() did not clear") }
    }
    if F.limit < 3 { failures.append("KeywordSessionFailures.limit too low to tolerate a stray error: \(F.limit)") }

    return failures
}
