import Foundation
import OpenWhispererKit

/// `PocketModelState` / `PocketReadiness`: where each Pocket model stands, as Settings, Diagnostics
/// and the `speak` tool say it. Before this, Kokoro's load gated "Running" and a banner; with
/// Pocket alone the server read "Running" while every reply was silent (first launch, a
/// six-language voice, a blocked download) and `speak` still answered "Speaking.".
func pocketReadinessFailures() -> [String] {
    var failures: [String] = []
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let english = PocketTTS.english
    let german = PocketTTS.model(language: "de")!

    func expectLine(_ model: PocketModel, _ state: PocketModelState, _ want: String) {
        let got = PocketReadiness.statusLine(for: model, state: state, now: now)
        if got != want { failures.append("PocketReadiness.statusLine(\(model.name), \(state)): expected \(want.debugDescription), got \(got.debugDescription)") }
    }
    expectLine(english, .ready, "English voice model: ready")
    // Not started says nothing about the disk: the files may be there, just not checked yet.
    expectLine(german, .notStarted, "German voice model: not loaded yet")
    expectLine(german, .downloading(received: 120_400_000, total: 219_275_000), "German voice model: downloading, 120 of 219 MB")
    expectLine(english, .checking, "English voice model: checking its files")
    expectLine(english, .failed(reason: "HTTP 403", retryAt: now.addingTimeInterval(300)),
               "English voice model: failed (HTTP 403); trying again in 5 min")
    expectLine(english, .failed(reason: "HTTP 403", retryAt: nil),
               "English voice model: failed (HTTP 403); trying again with the next reply")
    expectLine(english, .failed(reason: "HTTP 403", retryAt: now.addingTimeInterval(-5)),
               "English voice model: failed (HTTP 403); trying again with the next reply")
    expectLine(english, .resting(until: now.addingTimeInterval(30)),
               "English voice model: paused after failed lines; trying again in under a minute")
    expectLine(english, .unavailable(reason: "not a packaged app"), "English voice model: can't run (not a packaged app)")

    // The `speak` answer: nil only when the model is ready, and always the "Not spoken" shape the
    // muted message has, so the model neither retries nor claims it spoke.
    if PocketReadiness.notSpokenMessage(for: english, state: .ready, now: now) != nil {
        failures.append("PocketReadiness.notSpokenMessage: a ready model must not be reported as not spoken")
    }
    let states: [PocketModelState] = [
        .notStarted, .downloading(received: 0, total: 219_275_000), .checking,
        .failed(reason: "offline", retryAt: nil), .resting(until: now.addingTimeInterval(60)),
        .unavailable(reason: "not a packaged app"),
    ]
    for state in states {
        guard let message = PocketReadiness.notSpokenMessage(for: german, state: state, now: now) else {
            failures.append("PocketReadiness.notSpokenMessage(\(state)): expected a message, got nil")
            continue
        }
        if !message.hasPrefix("Not spoken: ") || !message.hasSuffix("Do not retry; reply in text only.") {
            failures.append("PocketReadiness.notSpokenMessage(\(state)): not the muted message's shape: \(message.debugDescription)")
        }
        if case .unavailable = state {} else if case .resting = state {} else if !message.contains("German") {
            failures.append("PocketReadiness.notSpokenMessage(\(state)): should name the language, got \(message.debugDescription)")
        }
    }
    let downloading = PocketReadiness.notSpokenMessage(for: german, state: .downloading(received: 120_400_000, total: 219_275_000), now: now)
    if downloading != "Not spoken: the German voice is still downloading (120 of 219 MB). Do not retry; reply in text only." {
        failures.append("PocketReadiness.notSpokenMessage(downloading): got \(downloading.debugDescription)")
    }
    // A rest that is over is ready again: the next line runs (what Settings shows, and `speak`).
    if PocketModelState.resting(until: now.addingTimeInterval(-1)).asOf(now) != .ready {
        failures.append("PocketModelState.asOf: a rest that is over is ready")
    }
    if PocketModelState.resting(until: now.addingTimeInterval(60)).asOf(now) != .resting(until: now.addingTimeInterval(60)) {
        failures.append("PocketModelState.asOf: a rest still running stays resting")
    }
    if PocketModelState.checking.asOf(now) != .checking { failures.append("PocketModelState.asOf: other states unchanged") }
    // A rest that is over is no reason: the next line runs again.
    if PocketReadiness.notSpokenMessage(for: english, state: .resting(until: now.addingTimeInterval(-1)), now: now) != nil {
        failures.append("PocketReadiness.notSpokenMessage: a rest that is over must not stop a reply")
    }
    let noLanguage = PocketReadiness.noLanguageMessage
    if !noLanguage.hasPrefix("Not spoken: ") || !noLanguage.hasSuffix("reply in text only.") {
        failures.append("PocketReadiness.noLanguageMessage: not the muted message's shape")
    }
    for name in ["English", "Spanish", "Italian", "Portuguese", "Dutch", "German", "French"] where !noLanguage.contains(name) {
        failures.append("PocketReadiness.noLanguageMessage: should name \(name), the languages that are spoken")
    }

    // What the UI keys on.
    let working: [PocketModelState] = [.notStarted, .downloading(received: 1, total: 2), .checking]
    let problems: [PocketModelState] = [.failed(reason: "x", retryAt: nil), .resting(until: now), .unavailable(reason: "x")]
    if !PocketModelState.ready.isReady || working.contains(where: \.isReady) || problems.contains(where: \.isReady) {
        failures.append("PocketModelState.isReady: only .ready is ready")
    }
    if !working.allSatisfy(\.isWorking) || problems.contains(where: \.isWorking) || PocketModelState.ready.isWorking {
        failures.append("PocketModelState.isWorking: not-started, downloading and checking, nothing else")
    }
    if !problems.allSatisfy(\.isProblem) || working.contains(where: \.isProblem) || PocketModelState.ready.isProblem {
        failures.append("PocketModelState.isProblem: failed, resting and unavailable, nothing else")
    }

    // Language names: the picker's, "English" for English.
    for (code, name) in [("en", "English"), ("de", "German"), ("pt", "Portuguese")]
    where PocketReadiness.languageName(code) != name {
        failures.append("PocketReadiness.languageName(\(code)): expected \(name), got \(PocketReadiness.languageName(code))")
    }

    return failures
}
