import OpenWhispererKit

/// The line in Settings → Dictation that says what dictation does now.
func dictationStatusFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("DictationStatus: \(label)") }
    }
    func status(_ recorder: OverlayBadge.Recorder = .idle, off: Bool = false, calibrating: Bool = false,
                playing: Bool = false, failed: Bool = false, ready: Bool = true, reply: Bool = false) -> DictationStatus {
        DictationStatus.current(recorder: recorder, handsFreeOff: off, calibrating: calibrating, playing: playing,
                                speechFailed: failed, speechReady: ready, replyCanBeSpoken: reply)
    }

    // The fault: "Ready" about a model that is still on its way, or that failed.
    for recorder in [OverlayBadge.Recorder.idle, .transcribing, .listening] {
        check("a model that loads is named (\(recorder))", status(recorder, ready: false, reply: true) == .modelLoading)
        check("a model that failed is named (\(recorder))", status(recorder, failed: true, ready: false, reply: true) == .modelFailed)
    }
    check("a recording is one while the model loads", status(.recording, ready: false) == .recording)
    check("ready only with the model", status() == .ready(replyCanBeSpoken: false))
    check("a reply can be spoken", status(reply: true) == .ready(replyCanBeSpoken: true))

    // The overlay says the same: its badge's word, in its colour, whatever the recorder does and whether
    // a reply is read aloud. A status that is the app's own has neither.
    let recorders: [OverlayBadge.Recorder] = [.idle, .recording, .transcribing, .listening]
    for recorder in recorders {
        for reading in [false, true] {
            let badge = OverlayBadge.current(recorder: recorder, speaking: reading, hasStatus: false, statusIsError: false)
            let now = status(recorder, playing: reading)
            check("the badge says \(badge.word), the line \(now.label) (\(recorder), reading \(reading))",
                  now.label == (badge.word.isEmpty ? "Ready" : badge.word + "…"))
            check("the line has the badge's colour (\(recorder), reading \(reading))",
                  now.colour(recorder: recorder, reading: reading) == badge.colour(reading: reading))
            for own in [status(recorder, off: true, playing: reading), .modelLoading, .modelFailed] {
                check("\(own.label) has the colour of what waits (\(recorder), reading \(reading))",
                      own.colour(recorder: recorder, reading: reading) == \.warn)
            }
        }
    }
    // As beside the wave, where the model's message comes before a reply.
    check("a reply over a model that loads", status(playing: true, ready: false) == .modelLoading)
    check("a reply over a model that failed", status(playing: true, failed: true, ready: false) == .modelFailed)

    check("Hands-Free off comes first", status(.recording, off: true, calibrating: true, playing: true, failed: true) == .handsFreeOff)
    check("calibrating", status(.listening, calibrating: true, playing: true) == .calibrating)
    check("speaking", status(playing: true, reply: true) == .speaking)
    check("transcribing and listening", status(.transcribing) == .transcribing && status(.listening) == .listening)

    let all: [DictationStatus] = [.handsFreeOff, .calibrating, .recording, .modelLoading, .modelFailed,
                                  .transcribing, .listening, .speaking, .ready(replyCanBeSpoken: false), .ready(replyCanBeSpoken: true)]
    check("every line differs", Set(all.map(\.label)).count == all.count)
    check("only a loaded model reads Ready", all.filter { $0.label.hasPrefix("Ready") }.count == 2)
    check("no promise that a reply will be spoken", !all.contains { $0.label.contains("will") })
    return failures
}
