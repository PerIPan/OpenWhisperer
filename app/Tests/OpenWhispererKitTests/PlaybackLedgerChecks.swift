import OpenWhispererKit

/// Checks for `PlaybackLedger`: which completions count, and what is played again after the audio
/// output changed.
func playbackLedgerFailures() -> [String] {
    var failures: [String] = []
    func check(_ ok: Bool, _ what: String) { if !ok { failures.append("PlaybackLedger: \(what)") } }

    var ledger = PlaybackLedger<String>()
    check(ledger.isEmpty, "starts empty")
    let one = ledger.add("one"), two = ledger.add("two")
    check(!ledger.played(one.id) && !ledger.isEmpty, "the first of two does not drain it")
    check(ledger.played(two.id) && ledger.isEmpty, "the last one drains it")
    check(!ledger.played(two.id), "a completion counts once")

    // A device change: the player also completes what it throws away. Through 2.1.1 that made the
    // count negative, and the next replies' "Speaking…" ended early or 10 s late.
    let a = ledger.add("a"), b = ledger.add("b"), c = ledger.add("c")
    _ = ledger.played(a.id)
    ledger.interrupted()
    check(!ledger.played(b.id) && !ledger.played(c.id), "completions from before the change do not count")
    let again = ledger.replay()
    check(again.map(\.clip) == ["b", "c"], "what was not heard to its end is played again, in order (got \(again.map(\.clip)))")
    let late = ledger.add("d")
    check(again.allSatisfy { !ledger.played($0.id) } && ledger.played(late.id),
          "a clip added after the change plays last, and then it is empty")

    // Barge-in: nothing left, and its completions do not touch the next reply.
    let old = ledger.add("old")
    ledger.removeAll()
    check(ledger.isEmpty, "removeAll empties it")
    let new = ledger.add("new")
    check(!ledger.played(old.id) && !ledger.isEmpty, "an old completion does not end the next reply")
    check(ledger.played(new.id), "the next reply ends on its own completion")

    // An output that changes again at every start must not repeat the same words forever.
    _ = ledger.add("x"); _ = ledger.add("y")
    for _ in 0..<4 { ledger.interrupted(); _ = ledger.replay() }
    check(!ledger.isStuck, "four replays are tried")
    ledger.interrupted()
    let fifth = ledger.replay()
    check(ledger.isStuck, "five in a row without a clip heard is stuck")
    _ = ledger.played(fifth[0].id)
    check(!ledger.isStuck, "a clip heard to its end clears it")

    // Shortcuts pressed while a long sentence plays interrupt it each time: that says nothing about
    // the output, and must not end the reply.
    var paused = PlaybackLedger<String>()
    let long = paused.add("long"), next = paused.add("next")
    for _ in 0..<12 {
        paused.interrupted()
        check(paused.replay(isRetry: false).map(\.clip) == ["long", "next"], "after a pause the cut sentence and the rest are played again")
    }
    check(!paused.isStuck, "pauses are not counted")
    check(!paused.played(long.id) && !paused.played(next.id), "completions from before a pause do not count")
    for _ in 0..<5 { paused.interrupted(); _ = paused.replay() }
    paused.interrupted()
    _ = paused.replay(isRetry: false)
    check(paused.isStuck, "a pause does not forgive an output that keeps failing")

    return failures
}
