import OpenWhispererKit

/// Checks for `FocusTarget` — the auto-focus saved-value classifier.
func focusTargetFailures() -> [String] {
    var failures: [String] = []

    func expect(_ stored: String, _ expected: FocusTarget, _ name: String) {
        let got = FocusTarget.parse(stored)
        if got != expected {
            failures.append("FocusTarget.\(name): parse(\(stored.debugDescription)) -> \(got); expected \(expected)")
        }
    }

    // Installed-app picks are tagged.
    expect("bundleid:com.microsoft.Word", .bundleID("com.microsoft.Word"), "taggedBundleID")
    expect("bundleid:net.whatsapp.WhatsApp", .bundleID("net.whatsapp.WhatsApp"), "taggedBundleID2")
    // Favorites + custom + legacy values are bare names (never misread as bundle ids).
    expect("Code", .name("Code"), "favoriteName")
    expect("Microsoft Word", .name("Microsoft Word"), "customName")
    expect("Code - Insiders", .name("Code - Insiders"), "nameWithDash")
    expect("My.App", .name("My.App"), "legacyNameWithDot")   // a dot no longer misroutes
    expect("", .name(""), "empty")

    // Round-trip: tag then parse yields the original bundle id.
    let tagged = FocusTarget.tag(bundleID: "com.apple.Notes")
    if FocusTarget.parse(tagged) != .bundleID("com.apple.Notes") {
        failures.append("FocusTarget.roundTrip: tag+parse did not yield com.apple.Notes (tagged=\(tagged))")
    }

    // Any app, named in the stored form: by its bundle id, else as macOS shows it, else not at all.
    for (bundleID, name, expected) in [
        ("com.mitchellh.ghostty", "Ghostty", "bundleid:com.mitchellh.ghostty"), ("com.apple.Notes", nil, "bundleid:com.apple.Notes"),
        (nil, "My Tool", "My Tool"), ("", "My Tool", "My Tool"), (nil, nil, nil), ("", "", nil),
    ] as [(String?, String?, String?)] {
        let got = FocusTarget.naming(bundleID: bundleID, name: name)
        if got != expected {
            failures.append("FocusTarget.naming(\(String(describing: bundleID)), \(String(describing: name))) -> \(String(describing: got)); expected \(String(describing: expected))")
        }
    }

    // Custom…: a typed name is stored trimmed; without one there is nothing to store, so the
    // previous target must not stay behind (Settings would show Custom, dictation go there).
    for (typed, expected) in [("  Zed ", "Zed"), ("Zed", "Zed"), ("", nil), ("   ", nil), ("bundleid:com.apple.Notes", "bundleid:com.apple.Notes")] as [(String, String?)] {
        let got = FocusTarget.stored(typed)
        if got != expected {
            failures.append("FocusTarget.stored(\(typed.debugDescription)) -> \(String(describing: got)); expected \(String(describing: expected))")
        }
    }

    return failures
}
