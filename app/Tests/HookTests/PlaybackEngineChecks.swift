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

/// A press of the trigger key in Hold-to-Talk interrupts a reply; only a dictation ends it.
///
/// Through 2.1.2 the press itself emptied the queue, so Ctrl+C with Ctrl as the trigger ended the
/// reply and all that waited behind it. What is dropped is decided in `ReplyQueue` (Kit, tested
/// there). It needs a key, a voice and an audio device, so the wiring is checked here, comments
/// stripped.
func replyPauseFailures() -> [String] {
    var failures: [String] = []
    let app = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    func code(_ file: String) -> String {
        guard let text = try? String(contentsOf: app.appendingPathComponent(file), encoding: .utf8) else {
            failures.append("\(file) could not be read in \(app.path)")
            return ""
        }
        return swiftCodeOnly(text)
    }
    let controller = code("TTSPlaybackController.swift"), dictation = code("DictationManager.swift")
    func body(_ function: String, _ code: String) -> String {
        guard let body = functionBody(named: function, in: code) else {
            failures.append("func \(function)() not found")
            return ""
        }
        return body
    }
    func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: The player

    let pause = body("pause", controller)
    if !pause.contains("queue.pause()") || !pause.contains("interruptEngine()") {
        failures.append("TTSPlaybackController.pause() must mark the texts (queue.pause) and stop the sound (interruptEngine)")
    }
    for end in [#"\bgeneration\b"#, "activeItemGen", "removeAll", #"playTask\?*\.cancel"#, #"\bstopEngine\("#, "removeLock"]
    where matches(end, pause) {
        failures.append("TTSPlaybackController.pause() must not end the reply (\(end)): the press may be a shortcut")
    }
    if !matches(#"queue\.goOn\(\)\s+endInterruption\(\)"#, body("goOn", controller)) {
        failures.append("TTSPlaybackController.goOn() must keep every text and play on (queue.goOn, endInterruption)")
    }
    // Whatever the press was, an engine it interrupted must not stay so: later clips would wait
    // in the ledger for ever.
    let bargeIn = body("bargeInFromPause", controller)
    if !matches(#"guard queue\.dropPaused\(\) else \{ return endInterruption\(\) \}"#, bargeIn) || bargeIn.contains("removeAll") {
        failures.append("TTSPlaybackController.bargeInFromPause() must drop only what the press marked (queue.dropPaused), and otherwise end the interruption")
    }
    var from = bargeIn.startIndex
    for step in ["generation += 1", "playTask?.cancel()", "stopEngine()", "removeLock()", "startNext()"] {
        guard let found = bargeIn.range(of: step, range: from..<bargeIn.endIndex) else {
            failures.append("TTSPlaybackController.bargeInFromPause() must do \(step), in the order of bargeIn(), then start what came since")
            break
        }
        from = found.upperBound
    }
    if !matches(#"guard engine\.isInterrupted else \{ return \}[\s\S]*restartEngine\(isRetry: false\)"#, body("endInterruption", controller)) {
        failures.append("TTSPlaybackController.endInterruption() must restart an interrupted engine, not counted as a retry, and never one that runs (its clips would play twice)")
    }
    // The microphone opens during the press, which can change the output (AirPods).
    let changed = body("outputChanged", controller)
    if let held = changed.range(of: "guard !queue.isPaused else { return }"), let restart = changed.range(of: "restartEngine(isRetry: true)") {
        if held.lowerBound > restart.lowerBound { failures.append("TTSPlaybackController.outputChanged() must check queue.isPaused before it restarts the engine") }
    } else {
        failures.append("TTSPlaybackController.outputChanged() must not play on while the trigger key is down (queue.isPaused), and restart the engine otherwise")
    }
    if !matches(#"while await self\.mustWait\(\)"#, body("startItem", controller))
        || !matches(#"if queue\.isPaused \{ return true \}"#, body("mustWait", controller)) {
        failures.append("A text whose turn comes while the trigger key is down must wait (mustWait: queue.isPaused)")
    }

    // MARK: The trigger key

    let down = body("holdToTalkDown", dictation)
    if down.contains("killTTS") || !matches(#"pauseReplies\(\)[\s\S]*recorder\.startRecording\(\)"#, down) {
        failures.append("holdToTalkDown() must only pause the replies: the press may be a shortcut")
    }
    for (release, isDictation) in [("holdToTalkUp", "true"), ("holdToTalkCancel", "false")] {
        let ends = body(release, dictation)
        guard let decide = ends.range(of: "endReplyPause(asDictation: \(isDictation))"),
              let recording = ends.range(of: "guard recorder.state == .recording") else {
            failures.append("\(release)() must call endReplyPause(asDictation: \(isDictation))")
            continue
        }
        if decide.lowerBound > recording.lowerBound {
            failures.append("\(release)() must end the pause also when the microphone did not open: before it looks at the recorder")
        }
    }
    let press = body("pauseReplies", dictation)
    if !matches(#"self\?\.endReplyPause\(asDictation: true\)"#, press) || !press.contains("deadline: .now() + HoldTiming.shortcutWindow") {
        failures.append("pauseReplies() must end the pause by itself after HoldTiming.shortcutWindow: a release can go unseen, and the mode can change")
    }
    // Two tasks can overtake each other; a pause that came after its end would last for ever.
    if !matches(#"let before = playerCall\s+playerCall = Task \{\s*await before\?\.value\s+await call\(controller\)\s*\}"#, body("tellPlayer", dictation)) {
        failures.append("tellPlayer() must run its calls one after the other, in the order they were made")
    }
    for call in ["pause()", "goOn()", "bargeInFromPause()", "bargeIn()"] {
        let all = dictation.components(separatedBy: ".\(call)").count - 1
        let ordered = dictation.components(separatedBy: "tellPlayer { await $0.\(call) }").count - 1
        if all != 1 || ordered != 1 {
            failures.append("DictationManager must call the player's \(call) once, through tellPlayer")
        }
    }
    return failures
}
