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

    check("Hands-Free off comes first", status(.recording, off: true, calibrating: true, playing: true, failed: true) == .handsFreeOff)
    check("calibrating", status(.listening, calibrating: true, playing: true) == .calibrating)
    check("playing", status(.listening, playing: true, ready: false) == .playing)
    check("transcribing and listening", status(.transcribing) == .transcribing && status(.listening) == .listening)

    let all: [DictationStatus] = [.handsFreeOff, .calibrating, .playing, .recording, .modelLoading, .modelFailed,
                                  .transcribing, .listening, .ready(replyCanBeSpoken: false), .ready(replyCanBeSpoken: true)]
    check("every line differs", Set(all.map(\.label)).count == all.count)
    check("only a loaded model reads Ready", all.filter { $0.label.hasPrefix("Ready") }.count == 2)
    check("no promise that a reply will be spoken", !all.contains { $0.label.contains("will") })
    check("what waits or failed has the dot for it", [DictationStatus.handsFreeOff, .modelLoading, .modelFailed].allSatisfy { $0.dot == .waiting }
            && status().dot == .live)
    return failures
}
