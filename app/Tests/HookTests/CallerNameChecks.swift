import Foundation

/// The name a program sends beside a text (`from`), on its way through the app: from
/// `/v1/audio/play` to the overlay, and nowhere else.
///
/// - **Only `/v1/audio/play` takes one.** In an agent's `speak` call the model would make it up, and
///   the sound of `/v1/audio/speech` is played by its caller. (That the two tools ask for none:
///   `mcpServerFailures` in the Kit's tests, `piSpeakToolFailures`.)
/// - **It belongs to the text whose turn it is,** so it is handed on where the player's queue
///   changes. Tied to `isPlaying`, which stays true from one text to the next, the first name would
///   stay up over the second text.
/// - **It is never stored, put into Diagnostics or answered by `/v1/state`, and never read aloud:**
///   every place that touches it is listed here, and any other fails. That no log call gets it is
///   `transcriptLogFailures`' to hold, how it is drawn `speakerLineFailures`'.
///
/// When it shows is decided and tested in the Kit (`OverlaySpeaker`). The player needs a voice and an
/// audio device, so its source is checked, comments stripped.
func callerNameFailures() -> [String] {
    let sources = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    let handOver = "TTSPlaybackState.shared.setCallerName(now.current?.callerName)"
    let toPlayer = "playback.play(text: input, voice: voice, callerName: request.callerName)"
    let overlay = "TranscriptionOverlay.swift"
    let way: [String: [String]] = [
        "TTSHTTPServer.swift": [toPlayer],
        "TTSPlaybackController.swift": [
            "func play(text: String, voice: String, callerName: String? = nil)",
            "queue.add(text: clipped, voice: voice, callerName: callerName)",
            handOver,
        ],
        "TTSPlaybackState.swift": [
            "@Published private(set) var callerName: String?",
            "func setCallerName(_ name: String?)",
            "if self.callerName != name { self.callerName = name }",
        ],
        // It keeps the name for as long as the text is read, and writes other things to files.
        overlay: [
            // The property, and the mirror's sink (the order of its lines: below).
            "@Published private(set) var callerName: String?",
            "private var callerNameCancellable: AnyCancellable?",
            "callerNameCancellable = TTSPlaybackState.shared.$callerName",
            "guard let self, self.callerName != name else { return }",
            "self.callerName = name",
            // Pictures.
            "callerName = SpeakerName.cleaned(scene.from)",
            // What shows, and the words for VoiceOver and the tooltip, in every style.
            "var shownCallerName: String? {",
            "OverlaySpeaker.shown(callerName: callerName, style: analyzerStyle, reading: isTTSPlaying,",
            "return OverlaySpeaker.state(badge, callerName: shownCallerName)",
            // The line itself.
            "let callerName: String\n",
            "Text(verbatim: callerName)",
            // LED Bars: the line, and the pause bar that makes way for it.
            "if overlay.interactionMode == .handsFree, overlay.shownCallerName == nil {",
            "if let callerName = overlay.shownCallerName {",
            "OverlaySpeakerLine(callerName: callerName, ink: colour(\\.ink),",
            // The same two in Wave.
            "if overlay.interactionMode == .handsFree, message == nil, overlay.shownCallerName == nil {",
            "if let callerName = overlay.shownCallerName {",
            "OverlaySpeakerLine(callerName: callerName, ink: OWColor.ink, plate: textPlateColor)",
        ],
    ]
    var failures: [String] = []
    func code(_ file: String) -> String {
        guard let found = sources.first(where: { $0.name == file })?.code else {
            failures.append("\(file) not found")
            return ""
        }
        return found
    }

    // Each of these once, and nothing else.
    for file in way.keys where !sources.contains(where: { $0.name == file }) { failures.append("\(file) not found") }
    for source in sources {
        var rest = source.code
        for use in way[source.name] ?? [] {
            guard let found = rest.range(of: use) else {
                failures.append("\(source.name) must \(source.name == overlay ? "take and show" : "hand on") who speaks with: \(use)")
                continue
            }
            rest.removeSubrange(found)
        }
        for line in rest.components(separatedBy: "\n") where line.range(of: "callerName", options: .caseInsensitive) != nil {
            failures.append("\(source.name) uses the name of who speaks in a place of its own; it goes from /v1/audio/play to the overlay and is "
                + "never stored, answered or read aloud: \(line.trimmingCharacters(in: .whitespaces))")
        }
    }

    // From `/v1/audio/play` alone.
    let server = code("TTSHTTPServer.swift")
    if let play = server.range(of: #"case ("POST", "/v1/audio/play"):"#),
       let next = server.range(of: #"case ("POST", "/v1/audio/stop"):"#, range: play.upperBound..<server.endIndex) {
        if !server[play.upperBound..<next.lowerBound].contains(toPlayer) {
            failures.append("TTSHTTPServer: only the case of /v1/audio/play may hand on who speaks")
        }
    } else {
        failures.append("TTSHTTPServer: the case of /v1/audio/play, followed by that of /v1/audio/stop, not found")
    }

    // Where the queue changes, after it changed.
    let queue = block(after: "private var queue = ReplyQueue()", in: code("TTSPlaybackController.swift"))
    if queue.flatMap({ block(after: "didSet", in: $0) })?.contains(handOver) != true {
        failures.append("TTSPlaybackController must hand over who speaks in the didSet of its queue: anywhere else one of the ways a text ends would be forgotten")
    }

    // The overlay takes it as it is, on DispatchQueue.main (RunLoop.main waits while a menu is
    // open), and before `isPlaying`: it is there when "Speaking" brings the overlay on screen.
    let mirror = functionBody(named: "mirrorTTSPlaybackState", in: code(overlay)) ?? ""
    let takes = #"TTSPlaybackState\.shared\.\$callerName\s+\.receive\(on: DispatchQueue\.main\)\s+\.sink \{ \[weak self\] name in"#
        + #"\s+guard let self, self\.callerName != name else \{ return \}\s+self\.callerName = name\s+\}"#
    if let name = mirror.range(of: takes, options: .regularExpression), let playing = mirror.range(of: "TTSPlaybackState.shared.$isPlaying") {
        if name.lowerBound > playing.lowerBound {
            failures.append("TranscriptionOverlay must take who speaks before it takes isPlaying, or the overlay comes on screen without the name")
        }
    } else {
        failures.append("TranscriptionOverlay.mirrorTTSPlaybackState() must take who speaks as TTSPlaybackState gives it, on DispatchQueue.main")
    }
    let writes = code(overlay).replacingOccurrences(of: "let callerName = ", with: "").components(separatedBy: "callerName = ").count - 1
    if writes != 2 || functionBody(named: "stage", in: code(overlay))?.contains("callerName = SpeakerName.cleaned(scene.from)") != true {
        failures.append("TranscriptionOverlay.callerName is written by the mirror and, for pictures, by stage(), which cleans it (SpeakerName.cleaned), and nowhere else (\(writes) writes)")
    }
    return failures
}
