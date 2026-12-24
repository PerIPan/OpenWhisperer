import Foundation

/// The clip-ended handler in `AudioPlaybackEngine` runs on an audio thread and must not call the
/// engine or the player.
///
/// `AVAudioPlayerNode.stop()` holds the engine's own lock while it waits for that handler, so an
/// `engine.isRunning` in it stops both threads for good (seen in a stress test, 24 Dec 2026): the
/// app would say nothing until it is started again. It needs an audio device, so the source is
/// checked, comments stripped.
func playbackEngineFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/AudioPlaybackEngine.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8) else {
        return ["AudioPlaybackEngine.swift could not be read at \(file.path)"]
    }
    let code = swiftCodeOnly(text)
    guard let call = code.range(of: "player.scheduleBuffer("), let open = code[call.upperBound...].firstIndex(of: "{") else {
        return ["AudioPlaybackEngine.swift: player.scheduleBuffer with its handler not found"]
    }
    var depth = 0, end = open
    for index in code[open...].indices {
        if code[index] == "{" { depth += 1 } else if code[index] == "}" { depth -= 1 }
        if depth == 0 { end = index; break }
    }
    let handler = code[open...end]
    guard handler.range(of: #"\b(self|engine|player|lock)\b"#, options: .regularExpression) == nil else {
        return ["AudioPlaybackEngine: the scheduleBuffer handler must only report the clip's id; calling the engine or the player from it can hang the app: \(handler)"]
    }
    return []
}
