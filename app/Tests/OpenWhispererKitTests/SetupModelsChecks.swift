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
                translation: TranslationDownload = .none,
                server: VoiceServerStatus = .running, serverFailure: String = "",
                voice: PocketModelState = .ready) -> SetupModels {
        SetupModels(speechFailed: speechFailed, speechReady: speechReady, speechLine: speechLine, translation: translation,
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

    // The menu's first line: there exactly while something loads, the speech model first.
    check("no line in the menu when nothing loads", models().menuLine == nil
            && models(speechFailed: true, speechReady: false, voice: .failed(reason: "offline", retryAt: nil)).menuLine == nil)
    check("the menu names the speech model before the voice",
          models(speechReady: false, speechLine: "Loading the speech model…", voice: .checking).menuLine == "Loading the speech model…")
    check("the menu names the voice once the speech model is ready",
          models(voice: .downloading(received: 120_000_000, total: 219_000_000)).menuLine == "English voice model: downloading, 120 of 219 MB")
    check("the menu names the server's start", models(server: .starting).menuLine == "Starting the voice server…")
    check("a speech model without a status has a line too", models(speechReady: false).menuLine == "Preparing the speech model…")

    // The translation model's files come while the normal model works: the hourglass and the menu
    // say so. When they did not come, nobody is kept from dictating, and nothing is on its way.
    let coming = models(speechLine: TranslationModelText.downloading(percent: 42), translation: .running)
    check("the translation model's download is on its way, and no problem",
          coming.working == [TranslationModelText.downloading(percent: 42)] && coming.problems.isEmpty)
    check("the menu names that download", coming.menuLine == "Downloading the translation model… 42% of about 948 MB")
    check("its first moment has a line too", models(translation: .running).menuLine == "Downloading the translation model… one-time, about 948 MB")
    let broken = models(speechLine: "The translation model was not downloaded: offline.", translation: .failed)
    check("a translation model that did not come is no reason to wait", broken.isReady && broken.menuLine == nil)
    check("the normal model that still loads is named first",
          models(speechReady: false, speechLine: "Preparing the speech model…", translation: .running).working == ["Preparing the speech model…"])

    // Every status `DictationManager` gives while the model loads, as the menu shows it.
    let kept = SetupModels.dictationKept
    let lines = [
        "Preparing the speech model… the first launch takes longer. Dictation will be ready when it finishes.":
            "Preparing the speech model… the first launch takes longer",
        "Downloading the speech model… one-time, about 1.5 GB. This can take a few minutes.":
            "Downloading the speech model… one-time, about 1.5 GB",
        "Downloading the speech model… 42% of about 1.5 GB (one-time).": "Downloading the speech model… 42% of about 1.5 GB",
        "Download done. Preparing the speech model…": "Download done. Preparing the speech model…",
        "Loading the speech model… the first dictation can take a minute or two.": "Loading the speech model…",
        TranslationModelText.preparing: "Download done. Preparing the translation model…",
        kept + TranslationModelText.preparing: "Download done. Preparing the translation model…",
        kept + "Downloading the speech model… 42% of about 1.5 GB (one-time).": "Downloading the speech model… 42% of about 1.5 GB",
        kept + "Download done. Preparing the speech model…": "Download done. Preparing the speech model…",
    ]
    for (status, expected) in lines where SetupModels.menuLine(status) != expected {
        check("in the menu \"\(status)\" must read \"\(expected)\", is \"\(SetupModels.menuLine(status))\"", false)
    }
    let long = String(repeating: "speech ", count: 20)
    check("a sentence too long for the menu is cut", SetupModels.menuLine(long).count == SetupModels.menuLineLimit
            && SetupModels.menuLine(long).hasSuffix("…"))
    for language in PocketTTS.models {
        let line = PocketReadiness.statusLine(for: language, state: .downloading(received: 120_000_000, total: 219_000_000), now: Date())
        check("\(line) fits the menu whole", SetupModels.menuLine(line) == line)
    }

    return failures
}
