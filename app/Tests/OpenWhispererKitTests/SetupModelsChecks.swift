import Foundation
import OpenWhispererKit

/// First-run setup's bottom line: "ready" only when dictation and spoken replies both work.
func setupModelsFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("SetupModels: \(label)") }
    }

    let voiceModel = PocketTTS.english
    func models(speechFailed: Bool = false, speechReady: Bool = true, speechLine: String? = nil,
                server: VoiceServerStatus = .running, serverFailure: String = "",
                voice: PocketModelState = .ready) -> SetupModels {
        SetupModels(speechFailed: speechFailed, speechReady: speechReady, speechLine: speechLine,
                    server: server, serverFailure: serverFailure, voice: voice,
                    voiceLine: PocketReadiness.statusLine(for: voiceModel, state: voice, now: Date()))
    }

    check("ready when both models are and the server runs", models().isReady)

    // The bug: the server runs once its port is bound, whatever the voice model is doing.
    let states: [PocketModelState] = [
        .notStarted, .downloading(received: 1_000_000, total: 219_000_000), .checking,
        .failed(reason: "offline", retryAt: nil), .resting(until: .distantFuture), .unavailable(reason: "x"),
    ]
    for state in states {
        check("not ready while the voice model is \(state)", !models(voice: state).isReady)
    }
    for server in [VoiceServerStatus.stopped, .starting, .error] {
        check("not ready while the server is \(server)", !models(server: server).isReady)
    }
    check("not ready while the speech model loads", !models(speechReady: false).isReady)
    check("not ready when the speech model failed", !models(speechFailed: true, speechReady: false).isReady)

    // Progress while working: a line for each model, with the voice model's megabytes.
    let both = models(speechReady: false, speechLine: "Downloading the speech model… 42%",
                      voice: .downloading(received: 120_000_000, total: 219_000_000))
    check("both downloads are shown", both.working.count == 2 && both.working[0].contains("42%")
            && both.working[1].contains("120 of 219 MB") && both.problems.isEmpty)
    check("the server's own start is named only when nothing else is left",
          models(server: .starting).working == ["Starting the voice server…"]
            && models(server: .starting, voice: .checking).working.count == 1)

    // The reason and the right Try Again on a problem.
    let voiceFailed = models(voice: .failed(reason: "offline", retryAt: nil))
    check("a failed voice model gives its reason", voiceFailed.problems.first?.text.contains("offline") == true
            && voiceFailed.problems.first?.retry == .voiceModel)
    let speechFailed = models(speechFailed: true, speechReady: false, speechLine: "No internet.")
    check("a failed speech model gives its reason",
          speechFailed.problems == [.init(text: "No internet.", retry: .speechModel)])
    let taken = models(server: .error, serverFailure: "Port 8000 is used by another program.")
    check("a taken port gives its reason",
          taken.problems.first?.text.hasPrefix("Port 8000 is used by another program.") == true
            && taken.problems.first?.retry == .voiceServer)
    check("a problem does not hide the other model's progress",
          models(speechFailed: true, speechReady: false, voice: .checking).working.count == 1)

    return failures
}
