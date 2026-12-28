import OpenWhispererKit

/// Checks for `OverlaySpeaker`: when the overlay names who speaks, and the words it does it with.
func overlaySpeakerFailures() -> [String] {
    var failures: [String] = []
    // Every pairing. One of them shows the name; without a name none does.
    for name in ["atlas", nil] {
        for reading in [true, false] {
            for recording in [true, false] {
                for hasMessage in [true, false] {
                    let got = OverlaySpeaker.shown(callerName: name, reading: reading, recording: recording, hasMessage: hasMessage)
                    let expected = (reading, recording, hasMessage) == (true, false, false) ? name : nil
                    if got != expected {
                        failures.append("OverlaySpeaker: name \(name ?? "none"), reading \(reading), recording \(recording), message \(hasMessage) "
                            + "shows \(got ?? "nothing"), expected \(expected ?? "nothing")")
                    }
                }
            }
        }
    }
    func check(_ got: String, _ want: String) {
        if got != want { failures.append("OverlaySpeaker: got \"\(got)\", expected \"\(want)\"") }
    }
    check(OverlaySpeaker.line("atlas"), "atlas speaks")
    // The tooltip and VoiceOver. "Speaking" is what the line says already; the badge's other words
    // stand in front of it: Hands-Free's ear, the dictation before it still being transcribed.
    check(OverlaySpeaker.state(.speaking, callerName: "atlas"), "atlas speaks")
    check(OverlaySpeaker.state(.listening, callerName: "atlas"), "Listening. atlas speaks")
    check(OverlaySpeaker.state(.transcribing, callerName: "atlas"), "Transcribing. atlas speaks")
    // The name in full, however long.
    let long = String(repeating: "m", count: SpeakerName.maxLength)
    check(OverlaySpeaker.state(.speaking, callerName: long), "\(long) speaks")
    // Without a name the badge's word, and one at rest too, where the badge has none.
    for (badge, word) in [(.speaking, "Speaking"), (.listening, "Listening"), (.transcribing, "Transcribing"),
                          (.recording, "Recording"), (.idle, "Ready")] as [(OverlayBadge, String)] {
        check(OverlaySpeaker.state(badge, callerName: nil), word)
    }
    return failures + whoSpeaksFailures()
}

/// The cases of the design ("When it shows"), with the player's own queue, which the name comes from.
/// Where the queue has moved on, `reading` still says true: the player says that it stopped later
/// than the queue changes, and between two texts it does not say it at all.
private func whoSpeaksFailures() -> [String] {
    var failures: [String] = []
    var queue = ReplyQueue()
    func check(_ want: String?, _ what: String, reading: Bool = true, recording: Bool = false, hasMessage: Bool = false) {
        let got = OverlaySpeaker.shown(callerName: queue.current?.callerName, reading: reading, recording: recording, hasMessage: hasMessage)
        if got != want { failures.append("Who speaks, \(what): shows \(got ?? "nothing"), expected \(want ?? "nothing")") }
    }
    /// The texts of these speakers, the first one's turn come.
    func say(_ speakers: String?...) -> [String] {
        queue = ReplyQueue()
        let ids = speakers.compactMap { queue.add(text: "Done.", voice: "pocket:heart", callerName: $0) }
        _ = queue.next()
        return ids
    }

    // It comes with "Speaking…", not while the text waits for a recording to end, and goes with its text.
    var ids = say("atlas")
    check(nil, "before the reading begins", reading: false)
    check("atlas", "while its text is read")
    _ = queue.next()
    check(nil, "after its text")

    // Each text its own; one without a name has none, whoever spoke before it.
    ids = say("atlas", nil, "release")
    check("atlas", "the first of three")
    _ = queue.next()
    check(nil, "a text without a name after a named one")
    _ = queue.next()
    check("release", "the third")

    // The trigger key: the recording has the row. After Ctrl+C the reply goes on, and so does the name.
    ids = say("atlas", "release")
    queue.pause()
    check(nil, "with the trigger key down", recording: true)
    queue.goOn()
    check("atlas", "after a shortcut")
    // A dictation: gone at once. A text that came during the press brings its own name.
    queue.pause()
    _ = queue.add(text: "Later.", voice: "", callerName: "web")
    _ = queue.dropPaused()
    check(nil, "after a dictation")
    _ = queue.next()
    check(nil, "a text that waits for the recording to end", recording: true)
    check("web", "a text that came during the press")

    // Mute, and a dictation in the other modes.
    ids = say("atlas", "release")
    queue.removeAll()
    check(nil, "after everything was stopped")

    // One text stopped by its id: the next one's name, or none. A waiting one stopped changes nothing.
    ids = say("atlas", "web", "release", nil)
    _ = queue.remove(id: ids[1])
    check("atlas", "with a waiting text stopped")
    _ = queue.remove(id: ids[0])
    check(nil, "with its text stopped")
    _ = queue.next()
    check("release", "after the stopped text")
    _ = queue.remove(id: ids[2])
    _ = queue.next()
    check(nil, "after a stopped text, one without a name")

    // Hands-Free: the microphone is open, so its sign stays, and the name stands beside it.
    ids = say("atlas")
    let badge = OverlayBadge.current(recorder: .listening, speaking: true, hasStatus: false, statusIsError: false)
    check("atlas", "in Hands-Free")
    if badge != .listening { failures.append("Who speaks, in Hands-Free: the badge is \(badge), expected the ear") }

    // "Show only while active": in with the overlay, out before it. When the reading ends the
    // overlay stays for `graceAfterReply`, without a name.
    for (reading, stays, want) in [(true, false, "atlas"), (false, true, nil)] as [(Bool, Bool, String?)] {
        let onScreen = OverlayPresence.isOnScreen(.init(enabled: true, activeOnly: true, recording: false, transcribing: false,
                                                        speaking: reading, problem: false, freshText: stays))
        if !onScreen { failures.append("Who speaks, only while active: the overlay is off screen, reading \(reading)") }
        check(want, "only while active, reading \(reading)", reading: reading)
    }
    return failures
}
