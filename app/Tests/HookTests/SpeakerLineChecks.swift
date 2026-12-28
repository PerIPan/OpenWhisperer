import Foundation

/// Who speaks, in the overlay: how the line is drawn, which only its source can show. When it shows
/// and what a name may hold is in the Kit and tested there (`OverlaySpeaker`, `SpeakerName`).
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
///   and the overlay tells it the truth: a reply that a recording has only paused still counts as read.
/// - **It is drawn whenever there is one,** under no other condition. `--render-overlay` compares each
///   scene that has a name with the same one without, and only in the states it draws.
/// - **What only a picture may have stays out of the running app:** a wave that stands still.
func speakerLineFailures() -> [String] {
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    guard let overlay = sources.first(where: { $0.name == "TranscriptionOverlay.swift" })?.code,
          let line = functionBody(named: "nameLine", in: overlay) else {
        return ["TranscriptionOverlay.swift: nameLine not found"]
    }
    var failures: [String] = []
    func count(_ text: String) -> Int { overlay.components(separatedBy: text).count - 1 }
    if !line.contains("Text(verbatim: name)") || line.components(separatedBy: "Text(").count != 3
        || (try? NSRegularExpression(pattern: #"\bname\b"#))?.numberOfMatches(in: line, range: NSRange(line.startIndex..., in: line)) != 1 {
        failures.append("OverlayTopRow.nameLine must draw the name with Text(verbatim:), and do nothing else with it: another program wrote it, and nothing in it may become a link")
    }
    // Nothing between the two: whatever kept the name from giving way would push the word out of view.
    if line.range(of: #"HStack\([^{}]*spacing: 0\) \{\s*Text\(verbatim: name\)\s*Text\(verbatim: OverlaySpeaker\.speaks\)\s*\.fixedSize\(\)\s*\}"#,
                  options: .regularExpression) == nil {
        failures.append("OverlayTopRow.nameLine must draw the app's word behind the name as a text of its own that never gives way "
            + "(OverlaySpeaker.speaks, .fixedSize()): a long name is cut in front of it, and never stands alone")
    }
    if !line.contains(".lineLimit(1)")
        || line.range(of: #"\.frame\(height: OverlayMetrics\.nameHeight\)[^{}]*\.clipped\(\)"#, options: .regularExpression) == nil {
        failures.append("OverlayTopRow.nameLine must be one line of a fixed height, cut there: no script and no accent may make the overlay higher than by that line")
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
    return failures
}
