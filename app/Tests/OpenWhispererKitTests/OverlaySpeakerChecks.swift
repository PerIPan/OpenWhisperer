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
    check(OverlaySpeaker.line("atlas"), "From atlas")
    // With the badge's own word, whichever stands beside a name: reading aloud, Hands-Free's ear,
    // the dictation before it still being transcribed.
    check(OverlaySpeaker.state(OverlayBadge.speaking.word, callerName: "atlas"), "Speaking, from atlas")
    check(OverlaySpeaker.state(OverlayBadge.listening.word, callerName: "atlas"), "Listening, from atlas")
    check(OverlaySpeaker.state(OverlayBadge.transcribing.word, callerName: "atlas"), "Transcribing, from atlas")
    check(OverlaySpeaker.state(OverlayBadge.speaking.word, callerName: nil), "Speaking")
    return failures
}
