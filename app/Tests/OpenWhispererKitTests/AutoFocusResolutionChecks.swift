import OpenWhispererKit

/// Checks for `AutoFocusResolution` — App Focus never falls back to another app.
func autoFocusResolutionFailures() -> [String] {
    var failures: [String] = []

    let ghostty = AutoFocusResolution.RunningApp(name: "Ghostty", bundleID: "com.mitchellh.ghostty", pid: 101)
    let insiders = AutoFocusResolution.RunningApp(name: "Code - Insiders", bundleID: "com.microsoft.VSCodeInsiders", pid: 202)
    let code = AutoFocusResolution.RunningApp(name: "Code", bundleID: "com.microsoft.VSCode", pid: 303)
    let safari = AutoFocusResolution.RunningApp(name: "Safari", bundleID: "com.apple.Safari", pid: 404)
    let nameless = AutoFocusResolution.RunningApp(name: nil, bundleID: nil, pid: 505)
    let vscode = AutoFocusResolution.RunningApp(name: "Code", bundleID: "com.microsoft.VSCode",
                                                bundleName: "Visual Studio Code", pid: 606)

    func expect(_ stored: String?, _ running: [AutoFocusResolution.RunningApp],
                _ expected: AutoFocusResolution, _ name: String) {
        let got = AutoFocusResolution.resolve(stored: stored, running: running)
        if got != expected {
            failures.append("AutoFocusResolution.\(name): resolve(\(stored.map { $0.debugDescription } ?? "nil")) -> \(got); expected \(expected)")
        }
    }

    // Off: nothing saved, empty, whitespace only.
    expect(nil, [safari], .off, "nilIsOff")
    expect("", [safari], .off, "emptyIsOff")
    expect("  \n\t", [safari], .off, "whitespaceIsOff")

    // Running: bundle id exact; name exact; name prefix; surrounding whitespace trimmed.
    expect("bundleid:com.mitchellh.ghostty", [safari, ghostty], .running(pid: 101), "bundleIDRunning")
    expect("Ghostty", [safari, ghostty], .running(pid: 101), "nameRunning")
    expect("Ghostty\n", [safari, ghostty], .running(pid: 101), "nameTrimmed")
    expect("Code", [insiders], .running(pid: 202), "namePrefix")
    // An exact name wins over an earlier prefix match.
    expect("Code", [insiders, code], .running(pid: 303), "exactBeatsPrefix")
    expect("Ghostty", [nameless, ghostty], .running(pid: 101), "namelessAppSkipped")

    // Loose names that 2.1.0 only "matched" through its fallback to the front app.
    expect("ghostty", [safari, ghostty], .running(pid: 101), "nameIgnoringCase")
    expect("Visual Studio Code", [safari, vscode], .running(pid: 606), "bundleFileName")
    expect("visual studio code", [vscode], .running(pid: 606), "bundleFileNameIgnoringCase")
    // Case-insensitive matching is whole-name only, never a prefix.
    expect("ghost", [ghostty], .notRunning(.name("ghost")), "noCaseInsensitivePrefix")

    // Not running: the bug. Before the fix these resolved to nil and the caller typed into
    // the app in front (Safari here), pressing Enter with Auto-Submit or hands-free.
    expect("Ghostty", [safari], .notRunning(.name("Ghostty")), "nameNotRunning")
    expect("bundleid:com.mitchellh.ghostty", [safari], .notRunning(.bundleID("com.mitchellh.ghostty")), "bundleIDNotRunning")
    expect("Ghostty", [], .notRunning(.name("Ghostty")), "nothingRunning")
    // A bundle id is never matched by name, nor a name by bundle id.
    expect("bundleid:Ghostty", [ghostty], .notRunning(.bundleID("Ghostty")), "bundleIDNotMatchedByName")
    expect("com.mitchellh.ghostty", [ghostty], .notRunning(.name("com.mitchellh.ghostty")), "nameNotMatchedByBundleID")
    // A longer saved name is not a prefix of a shorter running one.
    expect("Code - Insiders", [code], .notRunning(.name("Code - Insiders")), "longerNameNotRunning")

    // One wording per refusal.
    let lines: [(DeliveryRefusal, String)] = [
        (.focusAppNotOpen(appName: "Ghostty"), "Not typed: Ghostty is not open (App Focus)."),
        (.targetQuit, "Not typed: the app you dictated into has quit."),
        (.noAppToTypeInto, "Not typed: no app to type into."),
        (.notInFront(appName: "iTerm2"), "Not typed: iTerm2 did not come to the front."),
        (.notSubmitted(appName: "Mail"), "Typed, not sent: Mail did not come to the front."),
        (.enterNotPressed(appName: "Terminal"), "Not sent: Terminal did not come to the front."),
        (.partlyTyped(appName: "Ghostty"), "Typed only in part: Ghostty is no longer in front."),
        // Not "did not come to the front": it was in front, with a menu of Open Whisperer open over it.
        (.openWhispererInUse(.firstText), "Not typed: a menu or a window of Open Whisperer was in use."),
        (.openWhispererInUse(.moreText), "Typed only in part: a menu or a window of Open Whisperer was in use."),
        (.openWhispererInUse(.enter(afterText: true)), "Typed, not sent: a menu or a window of Open Whisperer was in use."),
        (.openWhispererInUse(.enter(afterText: false)), "Not sent: a menu or a window of Open Whisperer was in use."),
        // The list of apps is under Privacy & Security; the Accessibility in the sidebar has none.
        (.typingNotAllowed(inPart: false),
         "Not typed: Open Whisperer is not allowed in System Settings, Privacy & Security, Accessibility."),
        (.typingNotAllowed(inPart: true),
         "Typed only in part: Open Whisperer is no longer allowed in System Settings, Privacy & Security, Accessibility."),
        (.typingFailed(inPart: false), "Not typed: macOS made no key event."),
        (.typingFailed(inPart: true), "Typed only in part: macOS made no key event for the rest."),
        (.nothingHeard, "Nothing heard."),
        (.partMissing, "Not typed: a part of the dictation could not be transcribed."),
        (.endMissing, "Typed, not sent: the last part could not be transcribed."),
        (.modelWasSlow, "Not sent: the speech model took several minutes to get ready."),
        (.microphoneStopped, "Typed, not sent: the microphone stopped during the recording."),
        (.otherKeyPressed, "Not typed: another key was pressed during the recording."),
        (.lastNotFinished, "Not recording: the last dictation was not finished yet."),
        (.recordingTooLong, "Not typed: the recording was stopped after 10 minutes."),
        (.notTranscribed, "Not transcribed: the speech model failed. The dictation is lost."),
        (.transcriptionTimedOut, "Not transcribed: the speech model took too long. The dictation is lost."),
        (.handsFreeLeft, "Not transcribed: Hands-Free was switched off before the text was ready. The dictation is lost."),
    ]
    for (refusal, expected) in lines where refusal.message != expected {
        failures.append("DeliveryRefusal.\(refusal): got \(refusal.message.debugDescription); expected \(expected.debugDescription)")
    }
    // What did not all reach the app says where it is, and nothing else does. A bare "send"
    // leaves no text to find.
    let place = " It is in Recent Dictations, in the menu bar."
    for (refusal, message) in lines {
        let untyped = message.hasPrefix("Not typed") || message.hasPrefix("Typed only in part")
        if refusal.status() != message + (untyped ? place : "") {
            failures.append("DeliveryRefusal.\(refusal): status is \(refusal.status().debugDescription)")
        }
        if refusal.status(kept: false) != message {
            failures.append("DeliveryRefusal.\(refusal): with no text kept, status is \(refusal.status(kept: false).debugDescription)")
        }
    }
    // A dictation that waited for a speech model that then failed to load: the model's own message
    // is what the overlay shows, so it says that the dictation went with it. Said once.
    let modelFailed = "Speech model failed to load."
    let withLoss = DeliveryRefusal.withLostDictation(modelFailed)
    if withLoss != "The dictation is lost. " + modelFailed || DeliveryRefusal.withLostDictation(withLoss) != withLoss {
        failures.append("DeliveryRefusal.withLostDictation: got \(withLoss.debugDescription), then \(DeliveryRefusal.withLostDictation(withLoss).debugDescription)")
    }
    if !(DeliveryRefusal.overlaySeconds >= 4 && DeliveryRefusal.overlaySeconds <= 15) {
        failures.append("DeliveryRefusal.overlaySeconds = \(DeliveryRefusal.overlaySeconds); keep it readable but short (4–15 s)")
    }

    return failures
}
