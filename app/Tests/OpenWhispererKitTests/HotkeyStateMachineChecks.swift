import OpenWhispererKit

/// Checks for `HotkeyStateMachine` — the decision core behind issue #26 (hold-to-talk sticking).
func hotkeyStateMachineFailures() -> [String] {
    var failures: [String] = []
    typealias M = HotkeyStateMachine

    func expect(_ got: M.Event?, _ want: M.Event?, _ what: String) {
        if got != want { failures.append("HotkeyStateMachine \(what): got \(String(describing: got)), expected \(String(describing: want))") }
    }

    // A clean hold: down, then up.
    do {
        var m = M()
        expect(m.keyState(held: true, at: 10), .down, "clean hold press")
        expect(m.keyState(held: false, at: 10), .up, "clean hold release")
        if m.isDown { failures.append("HotkeyStateMachine: still down after a clean release") }
    }

    // THE #26 BUG: Ctrl+C during a hold. The old manager swallowed the release, so a recording
    // started on Ctrl-down never stopped. The combo must be reported — once — so hold-to-talk
    // can cancel, and the release after it must report nothing (no toggle on a shortcut).
    do {
        var m = M()
        expect(m.keyState(held: true, at: 10), .down, "combo press")
        expect(m.otherKeyDown(), .combo, "Ctrl+C during hold")
        expect(m.otherKeyDown(), nil, "second key in the same combo (reported once)")
        expect(m.keyState(held: false, at: 10), nil, "release after a combo")
        if m.isDown { failures.append("HotkeyStateMachine: still down after a combo release — next press would be ignored") }
        // The very next hold must work normally: no state leaks from the combo.
        expect(m.keyState(held: true, at: 10), .down, "press after a combo")
        expect(m.keyState(held: false, at: 10), .up, "release after a combo-free hold")
    }

    // Ctrl+click and Ctrl+scroll are shortcuts too: the recording is cancelled, once, and the
    // release types nothing.
    for (what, use) in [("click", { (m: inout M) in m.mouseDown(at: 10.4) }),
                        ("scroll", { (m: inout M) in m.scrolled(deltaX: 0, deltaY: -3, isMomentum: false, at: 10.4) }),
                        ("sideways scroll", { (m: inout M) in m.scrolled(deltaX: 1, deltaY: 0, isMomentum: false, at: 10.4) })] {
        var m = M()
        expect(use(&m), nil, "\(what) with trigger up")
        expect(m.keyState(held: true, at: 10), .down, "press before a \(what)")
        expect(use(&m), .combo, "\(what) during hold")
        expect(use(&m), nil, "second \(what) (reported once)")
        expect(m.keyState(held: false, at: 10), nil, "release after a \(what)")
        expect(m.keyState(held: true, at: 10), .down, "press after a \(what)")
    }

    // A trackpad still coasting from a flick, or fingers resting on it, cancel nothing.
    do {
        var m = M()
        _ = m.keyState(held: true, at: 10)
        expect(m.scrolled(deltaX: 0, deltaY: -40, isMomentum: true, at: 10.4), nil, "momentum scroll during hold")
        expect(m.scrolled(deltaX: 0, deltaY: 0, isMomentum: false, at: 10.4), nil, "scroll event without distance during hold")
        expect(m.keyState(held: false, at: 10), .up, "release after a coasting trackpad")
    }

    // A click or a scroll in the middle of a dictation (pointing at what is talked about) must not
    // throw it away: the release still finishes hold-to-talk, but is no tap for the toggle modes.
    for (what, use) in [("click", { (m: inout M, at: Double) in m.mouseDown(at: at) }),
                        ("scroll", { (m: inout M, at: Double) in m.scrolled(deltaX: 0, deltaY: -1, isMomentum: false, at: at) })] {
        var m = M()
        expect(m.keyState(held: true, at: 10), .down, "press before a late \(what)")
        expect(use(&m, 11.1), nil, "\(what) 1.1 s into the hold")
        expect(use(&m, 50), nil, "\(what) 40 s into the hold")
        expect(m.keyState(held: false, at: 51), .upAfterMouse, "release after a late \(what)")
        expect(m.keyState(held: true, at: 60), .down, "press after a late \(what)")
        expect(m.keyState(held: false, at: 60.2), .up, "a tap after a late \(what)")

        expect(m.keyState(held: true, at: 70), .down, "missed-release press, late \(what)")
        expect(use(&m, 80), nil, "\(what) before a missed release")
        _ = m.poll(held: false)
        expect(m.poll(held: false), .upAfterMouse, "poll recovers the release after a late \(what)")

        // Another key is a shortcut at any time.
        expect(m.keyState(held: true, at: 90), .down, "press before a late \(what) and a key")
        expect(use(&m, 95), nil, "\(what) before a key")
        expect(m.otherKeyDown(), .combo, "key after a late \(what)")
        expect(m.keyState(held: false, at: 96), nil, "release after a late \(what) and a key")

        // One that happened before the press, however late it is delivered.
        expect(m.keyState(held: true, at: 100), .down, "press after an earlier \(what)")
        expect(use(&m, 99.9), nil, "\(what) from before the press")
        expect(m.keyState(held: false, at: 100.2), .up, "release after an earlier \(what)")
    }

    // A wheel still turning when the key goes down is not meant for the key; a scroll that
    // begins after the press is.
    do {
        var m = M()
        for tick in 0..<5 { _ = m.scrolled(deltaX: 0, deltaY: -1, isMomentum: false, at: 9.2 + Double(tick) * 0.2) }
        expect(m.keyState(held: true, at: 10.1), .down, "press while a wheel turns")
        expect(m.scrolled(deltaX: 0, deltaY: -1, isMomentum: false, at: 10.2), nil, "wheel still turning")
        expect(m.scrolled(deltaX: 0, deltaY: -1, isMomentum: false, at: 10.4), nil, "wheel still turning, later")
        expect(m.scrolled(deltaX: 0, deltaY: -1, isMomentum: false, at: 10.9), .combo, "a new scroll right after the press")
        expect(m.keyState(held: false, at: 11), nil, "release after the new scroll")
    }

    // A key the app posts itself is no key of the user's. The last dictation is typed while the trigger
    // is down for the next one: as a combo it cancelled the line "Not recording", and swallowed a tap.
    do {
        var m = M()
        expect(m.keyState(held: true, at: 10), .down, "press before the app types")
        expect(m.otherKeyDown(mark: M.ownKeyMark), nil, "a key the app typed during hold")
        expect(m.keyState(held: false, at: 10.2), .up, "release after the app typed")
        expect(m.keyState(held: true, at: 20), .down, "press before the app types again")
        expect(m.otherKeyDown(mark: M.ownKeyMark), nil, "a key the app typed, before a real one")
        expect(m.otherKeyDown(mark: 0), .combo, "a real key while the app types")
        expect(m.otherKeyDown(mark: M.ownKeyMark), nil, "a key the app typed after a combo")
        expect(m.keyState(held: false, at: 21), nil, "release after a real key while the app typed")
        expect(m.keyState(held: true, at: 30), .down, "press before another program's key")
        expect(m.otherKeyDown(mark: 1), .combo, "a key another program posted, with a mark of its own")
        if M.ownKeyMark == 0 { failures.append("HotkeyStateMachine.ownKeyMark must not be 0: a real key has that") }
    }

    // Typing with the trigger NOT held is not a combo.
    do {
        var m = M()
        expect(m.otherKeyDown(), nil, "key with trigger up")
    }

    // Missed release (secure input swallowed the flagsChanged): the poll recovers it, but only
    // after two consecutive misses, so one stale read can't cut a dictation off.
    do {
        var m = M()
        expect(m.keyState(held: true, at: 10), .down, "missed-release press")
        expect(m.poll(held: false), nil, "first poll miss (debounced)")
        expect(m.poll(held: false), .up, "second poll miss recovers the release")
        expect(m.keyState(held: false, at: 10), nil, "late release event after poll recovery (deduped)")
        expect(m.poll(held: false), nil, "poll after release")
    }

    // A held key resets the debounce: miss, held, miss is NOT a release.
    do {
        var m = M()
        _ = m.keyState(held: true, at: 10)
        expect(m.poll(held: false), nil, "miss 1")
        expect(m.poll(held: true), nil, "held again")
        expect(m.poll(held: false), nil, "miss after a held read (counter reset)")
        if !m.isDown { failures.append("HotkeyStateMachine: a non-consecutive miss released the key") }
    }

    // A poll must never START a recording, even if it reads the key held while we think it's up
    // (a timer tick racing the release event).
    do {
        var m = M()
        expect(m.poll(held: true), nil, "poll held while up")
        if m.isDown { failures.append("HotkeyStateMachine: a poll moved the key down") }
    }

    // A missed release after a combo recovers silently (combo already reported, nothing to stop).
    do {
        var m = M()
        _ = m.keyState(held: true, at: 10)
        _ = m.otherKeyDown()
        _ = m.poll(held: false)
        expect(m.poll(held: false), nil, "poll release after combo")
        if m.isDown { failures.append("HotkeyStateMachine: combo + missed release left the key down") }
    }

    // Repeated press events while already down (autorepeat-ish noise) don't re-fire .down.
    do {
        var m = M()
        _ = m.keyState(held: true, at: 10)
        expect(m.keyState(held: true, at: 10), nil, "duplicate press")
    }

    // reset() (trigger key changed) forgets a hold in progress.
    do {
        var m = M()
        _ = m.keyState(held: true, at: 10)
        m.reset()
        expect(m.keyState(held: false, at: 10), nil, "release after reset")
    }

    return failures
}

/// Checks for `HoldTiming`: what another key does to a hold-to-talk recording, by its age.
func holdTimingFailures() -> [String] {
    var failures: [String] = []
    // Ctrl+C, also when the C comes slowly: the recording is discarded, without a word (#26).
    for age in [0, 0.05, 0.4, 1, 2] where HoldTiming.otherKey(after: age) != .discard {
        failures.append("HoldTiming: another key after \(age) s must discard the recording, as a shortcut")
    }
    // Through 2.1.2 a key brushed after 90 s deleted all of it.
    for age in [2.01, 3, 90, 599] where HoldTiming.otherKey(after: age) != .finishUntyped {
        failures.append("HoldTiming: another key after \(age) s must finish the recording, untyped")
    }
    if !(HoldTiming.shortcutWindow >= HotkeyStateMachine.mouseShortcutWindow && HoldTiming.shortcutWindow <= 3) {
        failures.append("HoldTiming.shortcutWindow = \(HoldTiming.shortcutWindow): longer loses dictations, shorter keeps shortcuts")
    }
    // A tap of the trigger key is no dictation, so nobody is told that nothing was heard.
    if HoldTiming.isMeantAsDictation(0.2) || !HoldTiming.isMeantAsDictation(0.6) {
        failures.append("HoldTiming.isMeantAsDictation: a tap is not, a hold of more than half a second is")
    }
    return failures
}

/// Checks for `TranscriptionBudget` and `RecordingCap`.
func transcriptionBudgetFailures() -> [String] {
    var failures: [String] = []

    if TranscriptionBudget.seconds(sampleCount: 0) != 35 {
        failures.append("TranscriptionBudget: floor changed from 35 s")
    }

    // The bug it fixes: a 2-minute translated dictation (~0.3x realtime => ~36-72 s decode
    // depending on the Mac) used to hit the flat 35 s watchdog and lose the audio.
    let twoMinutes = 120 * 16_000
    let budget = TranscriptionBudget.seconds(sampleCount: twoMinutes)
    if budget != 155 { failures.append("TranscriptionBudget: 2 min = \(budget), expected 155") }
    let slowDecode = 120.0 * 0.6   // translating checkpoint on a slower chip, 2x this Mac
    if budget < slowDecode * 2 {
        failures.append("TranscriptionBudget: 2 min budget \(budget) s leaves < 2x headroom over a \(slowDecode) s decode")
    }

    // At the recording cap, the budget still covers a slow translating decode.
    let capSamples = Int(RecordingCap.seconds * TranscriptionBudget.sampleRate)
    let atCap = TranscriptionBudget.seconds(sampleCount: capSamples)
    if atCap < RecordingCap.seconds * 0.6 * 1.5 {
        failures.append("TranscriptionBudget: budget at the \(RecordingCap.seconds) s cap (\(atCap) s) can't cover a 0.6x-realtime decode with margin")
    }

    // Negative input can't shrink the budget below the floor.
    if TranscriptionBudget.seconds(sampleCount: -5) != 35 {
        failures.append("TranscriptionBudget: negative sampleCount changed the budget")
    }
    return failures
}
