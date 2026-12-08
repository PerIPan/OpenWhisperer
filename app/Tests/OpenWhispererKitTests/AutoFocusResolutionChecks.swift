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

    // One wording per refusal; none points at Record Voice & Text (a placeholder in 2.1.0).
    let lines: [(DeliveryRefusal, String)] = [
        (.focusAppNotOpen(appName: "Ghostty"), "Not typed: Ghostty is not open (App Focus)."),
        (.targetQuit, "Not typed: the app you dictated into has quit."),
        (.notInFront(appName: "iTerm2"), "Not typed: iTerm2 did not come to the front."),
        (.notSubmitted(appName: "Mail"), "Typed, not sent: Mail did not come to the front."),
        (.enterNotPressed(appName: "Terminal"), "Not sent: Terminal did not come to the front."),
    ]
    for (refusal, expected) in lines where refusal.message != expected {
        failures.append("DeliveryRefusal.\(refusal): got \(refusal.message.debugDescription); expected \(expected.debugDescription)")
    }
    for (refusal, _) in lines where refusal.message.contains("Record Voice") {
        failures.append("DeliveryRefusal.\(refusal): points at Record Voice & Text, which keeps nothing yet")
    }
    if !(DeliveryRefusal.overlaySeconds >= 4 && DeliveryRefusal.overlaySeconds <= 15) {
        failures.append("DeliveryRefusal.overlaySeconds = \(DeliveryRefusal.overlaySeconds); keep it readable but short (4–15 s)")
    }

    return failures
}
