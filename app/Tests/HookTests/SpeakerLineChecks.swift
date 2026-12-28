import Foundation

/// Who speaks, in the overlay: how the line is drawn, which only its source can show. When it shows
/// and what a name may hold is in the Kit and tested there (`OverlaySpeaker`, `SpeakerName`).
///
/// - **The name is another program's.** `Text("From \(name)")` would read it as Markdown and make a
///   link of `[a](http://b)`: a literal with something in it is a localized string to SwiftUI.
/// - **It can't move the window.** The line has a height of its own and is cut there: an accent or a
///   tall script would make the row, and with it the window, higher.
/// - **It shows only when `OverlaySpeaker.shown` says so:** nothing else may read the overlay's name.
func speakerLineFailures() -> [String] {
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    guard let overlay = sources.first(where: { $0.name == "TranscriptionOverlay.swift" })?.code,
          let line = functionBody(named: "nameLine", in: overlay) else {
        return ["TranscriptionOverlay.swift: nameLine not found"]
    }
    var failures: [String] = []
    if !line.contains("Text(verbatim: OverlaySpeaker.line(name))") || line.components(separatedBy: "Text(").count != 2 {
        failures.append("OverlayTopRow.nameLine must draw the name with Text(verbatim:): another program wrote it, and nothing in it may become a link")
    }
    if !line.contains(".lineLimit(1)")
        || line.range(of: #"\.frame\(height: OverlayMetrics\.nameHeight\)[^{}]*\.clipped\(\)"#, options: .regularExpression) == nil {
        failures.append("OverlayTopRow.nameLine must be one line of a fixed height, cut there: no script and no accent may move the window")
    }
    let reads = sources.reduce(0) { $0 + $1.code.components(separatedBy: "overlay.callerName").count - 1 }
    if reads != 1 || !overlay.contains("OverlaySpeaker.shown(callerName: overlay.callerName, reading: overlay.isTTSPlaying,") {
        failures.append("the overlay's callerName may be read once, by OverlaySpeaker.shown: it says when a name shows (read \(reads) times)")
    }
    return failures
}
