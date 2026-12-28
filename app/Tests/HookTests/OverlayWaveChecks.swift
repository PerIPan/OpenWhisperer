import Foundation
import OpenWhispererKit

/// The overlay's recording wave, which only its source can show (no microphone and no display
/// here). Its numbers are in the Kit and tested there (`WaveLevels`).
///
/// - **The levels are not published.** The wave reads them on its own clock; a publish for every
///   microphone buffer would redraw it on top of that. The same goes for what silence detection
///   writes for every buffer.
/// - **The clock stands still when nothing can be seen to move:** with the microphone closed, and
///   with the overlay off screen. A `TimelineView` runs on in a window that is not shown, and
///   Hands-Free listens for hours.
/// - **No more than 20 frames a second.** The redraw rate is what the overlay costs.
/// - **While Hands-Free only listens the row moves one bar a redraw:** it has bars of its own then,
///   each as long as that state's redraw interval.
/// - **Hands-Free judges silence by the whole buffer,** never by the wave's 20 ms blocks.
/// - **What is over leaves no bars:** a recording's go when it ends, in Hands-Free too, where the microphone
///   stays open; and the speaking wave, which is not the sound but goes on while "Speaking" does, ends
///   with the last sound: the quiet at the end of a text's last clip is not played.
/// - **The marks of LED Bars fall as the Kit's checks say** (`PeakHold`): the app gives no numbers of its own.
/// - **The bars' colour is the Kit's word** (`OverlayWaveColour`: red, green, or gold for listening), and
///   the badge beside them has the same: the view chooses no colour but the casing's. The badge is always
///   there, since red and green are too close in lightness to be told apart without their hue.
/// - **The pause bar of Hands-Free has the colour of the wave it belongs to,** a recording's, from the same
///   rule in every style: gold would say that the app waits for its start word.
func overlayWaveFailures() -> [String] {
    var failures: [String] = []
    let files = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    func code(_ name: String) -> String { files.first { $0.name == name }?.code ?? "" }
    func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    let recorder = code("AudioRecorder.swift")
    if !matches(#"\n    var wave = WaveLevels\(\)"#, in: recorder) || matches(#"@Published[^\n]*WaveLevels"#, in: recorder) {
        failures.append("AudioRecorder.wave must not be published: the wave reads it on its own clock")
    }
    if !matches(#"didSet \{ if isOpen != \(engine != nil\) \{ isOpen = engine != nil \} \}"#, in: recorder) {
        failures.append("AudioRecorder.isOpen must follow the engine: the wave's clock runs by it")
    }
    let silence = functionBody(named: "updateSilenceState", in: recorder) ?? ""
    if !silence.contains("if isSilent != nowSilent { isSilent = nowSilent }")
        || !silence.contains("if silenceStart != nil { silenceStart = nil }") {
        failures.append("updateSilenceState() runs for every buffer: it may publish only what changed")
    }
    if !silence.contains("let nowSilent = safeRawRMS < threshold") || silence.contains("wave")
        || !(functionBody(named: "measure", in: recorder) ?? "").contains("rawRMS = blocks.rms") {
        failures.append("Hands-Free must judge silence by the whole buffer's RMS (rawRMS), not by the wave's blocks")
    }
    if !(functionBody(named: "closeEngine", in: recorder) ?? "").contains("wave = WaveLevels()") {
        failures.append("closeEngine() must clear the wave, or the last recording's bars stay")
    }

    let flush = functionBody(named: "flushAndContinueFloat", in: recorder) ?? ""
    if !matches(#"wave = WaveLevels\(\)\s+state = \.uploading"#, in: flush) {
        failures.append("flushAndContinueFloat() must clear the wave: the microphone stays open in Hands-Free, and the recording's bars would go along the row for a second more")
    }

    let startItem = functionBody(named: "startItem", in: code("TTSPlaybackController.swift")) ?? ""
    let ends = "if index == sentences.count - 1 { samples = PocketWAV.endingWithSound(samples) }"
    let uses = files.reduce(0) { $0 + $1.code.components(separatedBy: "endingWithSound(").count - 1 }
    if !startItem.contains("for (index, sentence) in sentences.enumerated()") || uses != 1
        || !matches(NSRegularExpression.escapedPattern(for: ends) + #"\s+scheduledFrames \+= samples\.count\s+self\.engine\.schedule\(samples,"#, in: startItem) {
        failures.append("TTSPlaybackController must play a text's last clip, and no other, without the quiet at its end (PocketWAV.endingWithSound): the speaking wave goes on until the player is done, and the quiet between two sentences is their pause")
    }

    let holds = files.flatMap { $0.code.components(separatedBy: "PeakHold(").dropFirst() }
    if holds.isEmpty || !holds.allSatisfy({ $0.hasPrefix(")") }) {
        failures.append("The app must take PeakHold as it comes, PeakHold(): how fast a mark falls is the Kit's word, and tested there")
    }

    let overlay = code("TranscriptionOverlay.swift")
    guard let start = overlay.range(of: "struct OverlayWave: View"),
          let end = overlay.range(of: "struct SilenceProgressBar", range: start.upperBound..<overlay.endIndex) else {
        return failures + ["TranscriptionOverlay.swift: OverlayWave not found before SilenceProgressBar"]
    }
    let wave = String(overlay[start.lowerBound..<end.lowerBound])
    if !matches(#"paused: !recorder\.isOpen \|\| !onScreen\b"#, in: wave)
        || !matches(#"onScreen: overlay\.isOnScreen\b"#, in: overlay) {
        failures.append("The recording wave's clock must pause while the microphone is closed and while the overlay is off screen")
    }
    if !matches(#"recorder\.state == \.listening \? Self\.listeningFrameInterval : Self\.frameInterval"#, in: wave) {
        failures.append("The wave must be drawn on the slower clock while Hands-Free only listens")
    }
    if !matches(#"wave\.shown\(at: [^{}]*listening: recorder\.state == \.listening\)"#, in: wave) {
        failures.append("The wave must ask for the listening bars while Hands-Free only listens, or the row jumps five bars a redraw")
    }
    // What the colour is for: read in one place, for both the still wave and the moving ones.
    if !wave.contains("let state = OverlayWaveState.current(recorder: recorder.state.inOverlay, reading: reading)")
        || wave.components(separatedBy: "state: state").count != 5 {
        failures.append("OverlayWave must colour every wave it draws, the still one of Reduce Motion too, by OverlayWaveState.current")
    }
    let drawing = functionBody(named: "draw", in: wave) ?? ""
    if !drawing.contains("OverlayWaveColour.of(state, face: onGlass ? .glass : .themed)")
        || !drawing.contains("colour.stops.map { OWColor.token($0.colour).opacity($0.opacity) }")
        || !drawing.contains("context.opacity = colour.opacity")
        || matches(#"OWColor\.(?!page\b|token\()|\bColor\.|static (let|var) \w*[cC]olou?r"#, in: wave) {
        failures.append("OverlayWave must take the colours of its bars from OverlayWaveColour (Kit), choose none itself but the casing's, and keep none")
    }
    if !matches(#"OverlayWave\(recorder: overlay\.currentRecorder,\s*reading: overlay\.isTTSPlaying,"#, in: overlay) {
        failures.append("OverlayWave must be told whenever a text is read aloud, in Hands-Free too: its bars are green then")
    }
    let badges = overlay.components(separatedBy: "OverlayBadgeView(badge: badge, reading: overlay.isTTSPlaying,").count - 1
    if badges != 2 || overlay.components(separatedBy: "OverlayBadgeView(").count - 1 != badges
        || !overlay.contains(".foregroundColor(OWColor.token(badge.colour(reading: reading)))") {
        failures.append("The badge must stand beside the wave and beside a message, under no condition, in the colour the Kit gives it")
    }
    if !matches(#"HStack\(alignment: \.top, spacing: 8\) \{\s*OverlayBadgeView\([^{}]*\{\s*OverlayWave\("#, in: overlay) {
        failures.append("OverlayTopRow must draw the badge in front of the wave, always: its symbol tells recording from speaking without the hue")
    }
    let pauses = overlay.components(separatedBy: "SilenceProgressBar(").dropFirst().map { $0.components(separatedBy: "stillPause:")[0] }
    let red = "OverlayWaveState.recording.colour)"
    if pauses.count != 2 || !pauses.allSatisfy({ $0.contains("fill: colour(\(red)") || $0.contains("fill: OWColor.token(\(red)") }) {
        failures.append("SilenceProgressBar must fill in the colour the Kit gives a recording's wave (OverlayWaveState.recording.colour), in Wave and in the other styles")
    }
    let pause = block(after: "struct SilenceProgressBar: View", in: overlay) ?? ""
    if matches(#"OWColor|\bColor\.|\bColor\("#, in: pause) || !pause.contains(".fill(fill)") || matches(#"let (track|fill): Color ?="#, in: pause) {
        failures.append("SilenceProgressBar must draw with the colours it is given, and choose none itself")
    }
    let limits: [(name: String, least: Double)] = [("frameInterval", 0.05), ("listeningFrameInterval", 0.1)]
    for (name, least) in limits {
        let declared = wave.range(of: "static let \(name): Double = [0-9.]+", options: .regularExpression)
        let number = declared.flatMap { wave[$0].components(separatedBy: "= ").last } ?? ""
        guard let value = Double(number), value >= least else {
            failures.append("OverlayWave.\(name) must be \(least) s or more, got \(number): the redraw rate is what the overlay costs")
            continue
        }
        let bar = WaveLevels.blockSeconds * Double(WaveLevels.listeningBlocks)
        if name == "listeningFrameInterval", abs(value - bar) > 1e-9 {
            failures.append("One listening bar must be as long as the redraw interval of that state, \(number) s, or the row does not move one bar a redraw: it is \(bar) s")
        }
    }
    return failures
}
