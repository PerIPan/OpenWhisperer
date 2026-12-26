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

/// `TTSPlaybackController.stop(id:)` stops one text and never the others.
///
/// `bargeIn()`, a new `generation` or an emptied queue would silence every agent's words. Without a
/// new `activeItemGen`, what the stopped text's synthesis still reports would count for the next
/// one. It needs a voice and an audio device, so the source is checked, comments stripped.
func stopOneTextFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/TTSPlaybackController.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8),
          let stop = functionBody(named: "stop", in: swiftCodeOnly(text)) else {
        return ["TTSPlaybackController.swift: func stop() not found at \(file.path)"]
    }
    var failures: [String] = []
    for wrong in [#"\bbargeIn\("#, #"\bgeneration\b"#, #"\bremoveAll\("#, #"\bgiveUp\("#]
    where stop.range(of: wrong, options: .regularExpression) != nil {
        failures.append("TTSPlaybackController.stop(id:) must stop one text only; it must not use \(wrong)")
    }
    let steps = ["queue.remove(id: id)", "guard place == .current else { return true }", "activeItemGen += 1",
                 "playTask?.cancel()", "stopEngine()", "startNext()"]
    var from = stop.startIndex
    for step in steps {
        guard let found = stop.range(of: step, range: from..<stop.endIndex) else {
            failures.append("TTSPlaybackController.stop(id:) must do, in this order: \(steps.joined(separator: ", ")); missing: \(step)")
            break
        }
        from = found.upperBound
    }
    return failures
}
