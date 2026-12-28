import Foundation

/// Who speaks, in the overlay: how the line is drawn, which only its source can show. When it shows
/// and what a name may hold is in the Kit and tested there (`OverlaySpeaker`, `SpeakerName`).
///
/// - **The name is another program's.** `Text("From \(name)")` would read it as Markdown and make a
///   link of `[a](http://b)`: a literal with something in it is a localized string to SwiftUI.
/// - **It can't move the window.** The line has a height of its own and is cut there: an accent or a
///   tall script would make the row, and with it the window, higher.
/// - **It shows only when `OverlaySpeaker.shown` says so:** nothing else may read the overlay's name,
///   and the overlay tells it the truth: a reply that a recording has only paused still counts as read.
/// - **It is drawn, and in the app's own layout.** The pictures compare sizes, and the name changes none:
///   a name that is never drawn passes there. What only a picture may have stays out of the running app:
///   a wave that stands still, and the second layout until the owner has chosen.
func speakerLineFailures() -> [String] {
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    guard let overlay = sources.first(where: { $0.name == "TranscriptionOverlay.swift" })?.code,
          let line = functionBody(named: "nameLine", in: overlay) else {
        return ["TranscriptionOverlay.swift: nameLine not found"]
    }
    var failures: [String] = []
    func count(_ text: String) -> Int { overlay.components(separatedBy: text).count - 1 }
    if !line.contains("Text(verbatim: OverlaySpeaker.line(name))") || line.components(separatedBy: "Text(").count != 2
        || (try? NSRegularExpression(pattern: #"\bname\b"#))?.numberOfMatches(in: line, range: NSRange(line.startIndex..., in: line)) != 1 {
        failures.append("OverlayTopRow.nameLine must draw the name with Text(verbatim:), and do nothing else with it: another program wrote it, and nothing in it may become a link")
    }
    if !line.contains(".lineLimit(1)")
        || line.range(of: #"\.frame\(height: OverlayMetrics\.nameHeight\)[^{}]*\.clipped\(\)"#, options: .regularExpression) == nil {
        failures.append("OverlayTopRow.nameLine must be one line of a fixed height, cut there: no script and no accent may move the window")
    }
    let reads = sources.reduce(0) { $0 + $1.code.components(separatedBy: "overlay.callerName").count - 1 }
    // The whole of it: the last two arguments are the rule, and nothing may be put around the answer.
    let shown = #"private var callerName: String\? \{\s*OverlaySpeaker\.shown\(callerName: overlay\.callerName, reading: overlay\.isTTSPlaying,"#
        + #"\s+recording: overlay\.recorderState == \.recording, hasMessage: message != nil\)\s*\}"#
    if reads != 1 || overlay.range(of: shown, options: .regularExpression) == nil {
        failures.append("the overlay's callerName may be read once, by OverlaySpeaker.shown, which is told of a recording and of a message: "
            + "it says when a name shows (read \(reads) times)")
    }
    // Defined once and called once, for every name that shows.
    if count("if let callerName { nameLine(callerName) }") != 1 || count("nameLine(") != 2 {
        failures.append("OverlayTopRow must draw the name whenever there is one to show, in one place: if let callerName { nameLine(callerName) }")
    }
    // Nothing is staged there: `stage` alone sets it.
    if !overlay.contains("var stillMoment: Double? { staging?.moment }") || count("staging = ") != 1
        || functionBody(named: "stage", in: overlay)?.contains("staging = ") != true {
        failures.append("TranscriptionOverlay.stillMoment must be nil in the running app: the speaking wave stands still in a picture only")
    }
    if overlay.contains("nameUnderWave"), !overlay.contains("var nameUnderWave: Bool { staging?.nameUnderWave ?? false }") {
        failures.append("TranscriptionOverlay.nameUnderWave must be false in the running app: the second layout is for the owner's choice, in pictures only")
    }
    return failures
}
