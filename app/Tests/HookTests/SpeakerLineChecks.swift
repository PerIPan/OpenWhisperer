import Foundation

/// Who speaks, in the overlay: how the line is drawn, which only its source can show. When it shows, in
/// which styles, and what a name may hold is in the Kit and tested there (`OverlaySpeaker`,
/// `OverlayStyle.showsCallerName`, `SpeakerName`).
///
/// - **The name is another program's.** `Text("\(name) speaks")` would read it as Markdown and make a
///   link of `[a](http://b)`: a literal with something in it is a localized string to SwiftUI.
/// - **It never stands alone.** "speaks" is the app's, and what keeps a name from passing for the app's
///   own words. It is a text of its own that never gives way, so a long name is cut in front of it.
///   In one text with the name it would be the first thing cut.
/// - **It makes the overlay one line higher, never more.** The line has a height of its own and is cut
///   there, whatever height a macOS or a font gives an accent or a tall script. No picture shows it
///   missing: on macOS 27 the line is as high without it.
/// - **It shows only when `OverlaySpeaker.shown` says so:** nothing else may read the overlay's name,
///   and the overlay tells it the truth: the style that is drawn, a message, how long a recording has
///   lasted, and that a reply which a recording has only paused still counts as read.
/// - **It is drawn whenever there is one,** under no other condition: once under the wave, once under the
///   bars, and there outside of what is drawn again for the sound. `--render-overlay` compares each
///   scene that has a name with the same one without and with another name, and only in the states it
///   draws. So the statement is held here with what stands before it: a condition around it, or a
///   modifier on the line that hides it in some state, fails.
/// - **A recording hides it with the overlay's own patience** (`appearDelayForRecording`): with Ctrl as
///   the key, every Ctrl+C is a recording for a moment.
/// - **What only a picture may have stays out of the running app:** a wave, a sound and a pause that
///   stand still.
func speakerLineFailures() -> [String] {
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    guard let overlay = sources.first(where: { $0.name == "TranscriptionOverlay.swift" })?.code,
          let line = block(after: "struct OverlaySpeakerLine: View", in: overlay) else {
        return ["TranscriptionOverlay.swift: OverlaySpeakerLine not found"]
    }
    var failures: [String] = []
    func count(_ text: String) -> Int { overlay.components(separatedBy: text).count - 1 }
    func matches(_ pattern: String, in text: String) -> Int {
        (try? NSRegularExpression(pattern: pattern))?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? -1
    }
    // The property and the text: nothing else is done with it.
    if !line.contains("Text(verbatim: callerName)") || line.components(separatedBy: "Text(").count != 3
        || matches(#"\bcallerName\b"#, in: line) != 2 {
        failures.append("OverlaySpeakerLine must draw the name with Text(verbatim:), and do nothing else with it: another program wrote it, and nothing in it may become a link")
    }
    // Nothing between the two: whatever kept the name from giving way would push the word out of view.
    if matches(#"HStack\([^{}]*spacing: 0\) \{\s*Text\(verbatim: callerName\)\s*Text\(verbatim: OverlaySpeaker\.speaks\)\s*\.fixedSize\(\)\s*\}"#, in: line) != 1 {
        failures.append("OverlaySpeakerLine must draw the app's word behind the name as a text of its own that never gives way "
            + "(OverlaySpeaker.speaks, .fixedSize()): a long name is cut in front of it, and never stands alone")
    }
    if !line.contains(".lineLimit(1)")
        || matches(#"\.frame\(height: OverlayMetrics\.nameHeight\)[^{}]*\.clipped\(\)"#, in: line) != 1 {
        failures.append("OverlaySpeakerLine must be one line of a fixed height, cut there: no script and no accent may make the overlay higher than by that line")
    }
    // The whole of it: the arguments are the rule, and nothing may be put around the answer. That the
    // name is read nowhere else is `callerNameFailures`' to hold: it lists every line that has it.
    let shown = "var shownCallerName: String? { OverlaySpeaker.shown(callerName: callerName, style: analyzerStyle, reading: isTTSPlaying, "
        + "recordingFor: recordingFor, hasMessage: statusText != nil) }"
    if !oneSpaced(overlay).contains(shown) {
        failures.append("the overlay's callerName may be read by OverlaySpeaker.shown alone, which is told of the style, of a recording and of a message: it says when a name shows")
    }
    // Defined once, and drawn once under the wave and once under the bars, for every name that shows: from
    // the last modifier of what stands above it to the end of the stack both are in.
    let underWave = #".frame(height: OverlayMetrics.waveHeight) .frame(maxWidth: .infinity) "#
        + #"if let callerName = overlay.shownCallerName { "#
        + #"OverlaySpeakerLine(callerName: callerName, ink: OWColor.ink, plate: textPlateColor) } }"#
    let underBars = #"} .frame(height: overlay.barsHeight.map { max($0 - edge * 2, 0) }) "#
        + #"if let callerName = overlay.shownCallerName { "#
        + #"OverlaySpeakerLine(callerName: callerName, ink: colour(\.ink), "#
        + #"plate: plated ? .clear : colour(\.page).opacity(overlay.plate(OverlayMetrics.textPlate))) "#
        + #".padding(.horizontal, OverlayMetrics.edge - edge) .padding(.top, OverlayMetrics.nameGap) "#
        + #".frame(maxWidth: .infinity, alignment: .leading) .reportsHeight(NameHeightKey.self) } }"#
    let places = [("under the wave (OverlayTopRow)", block(after: "struct OverlayTopRow: View", in: overlay), underWave),
                  ("under the bars (analyzerLayout)", functionBody(named: "analyzerLayout", in: overlay), underBars)]
    for (place, code, drawn) in places where oneSpaced(code ?? "").components(separatedBy: drawn).count != 2 {
        failures.append("the overlay must draw the name whenever there is one to show, in one place \(place), under no other condition and with nothing on the line "
            + "that could hide it. If you changed its look, write the new code into this check: \(drawn)")
    }
    if count("OverlaySpeakerLine(") != 2 {
        failures.append("the name is drawn in two places, under the wave and under the bars, never in both at once: \(count("OverlaySpeakerLine(")) found")
    }

    // From the start of a recording to its end, and the wait of the one before it never counts for the next.
    let timer = #"recordingWork\?\.cancel\(\)\s+recordingWork = nil\s+guard recorderState == \.recording else \{\s+if recordingFor != nil \{ recordingFor = nil \}\s+return\s+\}"#
        + #"\s+recordingFor = 0\s+let lasts = DispatchWorkItem \{ \[weak self\] in self\?\.recordingFor = OverlayPresence\.appearDelayForRecording \}"#
        + #"\s+recordingWork = lasts\s+DispatchQueue\.main\.asyncAfter\(deadline: \.now\(\) \+ OverlayPresence\.appearDelayForRecording, execute: lasts\)"#
    if matches(timer, in: functionBody(named: "timeRecording", in: overlay) ?? "") != 1
        || !overlay.contains("didSet { if oldValue != recorderState { timeRecording() } }") {
        failures.append("TranscriptionOverlay.timeRecording must say how long a recording lasts, whenever the recorder's state changes: 0 at its start, "
            + "OverlayPresence.appearDelayForRecording after that time, nil when it is over, and the wait of a recording that ended is cancelled")
    }
    let writes = matches(#"\brecordingFor = "#, in: overlay)
    if writes != 4 || functionBody(named: "stage", in: overlay)?.contains("recordingFor = scene.recorder == .recording ? scene.recordingFor : nil") != true {
        failures.append("TranscriptionOverlay.recordingFor is written by timeRecording and, for pictures, by stage(), and nowhere else (\(writes) writes)")
    }

    // Nothing is staged there: `stage` alone sets it.
    for still in ["stillMoment: Double? { staging?.moment }", "stillBands: [Float]? { staging?.bands }", "stillPause: Double? { staging?.pause }"]
    where !overlay.contains("var \(still)") {
        failures.append("TranscriptionOverlay must be nil in the running app, and set in a picture only: var \(still)")
    }
    if count("staging = ") != 1 || functionBody(named: "stage", in: overlay)?.contains("staging = ") != true {
        failures.append("TranscriptionOverlay.staging is set by stage() alone: in the running app nothing stands still for a picture")
    }
    return failures
}
