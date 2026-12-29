import Foundation

/// How a dictation ends in `DictationManager`: no way to end one may drop what was said without a
/// word. The app target is not unit-testable here (no microphone, no screen), so the source is
/// checked, comments stripped. The wording and the decisions are in Kit and tested there.
func dictationOutcomeFailures() -> [String] {
    var failures: [String] = []
    let path = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/DictationManager.swift")
    guard let text = try? String(contentsOf: path, encoding: .utf8) else {
        return ["DictationManager.swift could not be read at \(path.path)"]
    }
    let code = swiftCodeOnly(text)
    func body(_ function: String) -> String {
        guard let body = functionBody(named: function, in: code) else {
            failures.append("DictationManager.swift: func \(function)() not found")
            return ""
        }
        return body
    }

    // MARK: The mode is changed

    // Hold-to-Talk and Press-to-Talk finish each other's recordings. Through 2.1.2 the switch
    // stopped the recorder and cancelled the transcription, without a word.
    let modeChange = body("handleModeChange")
    for drop in ["stopEngine(", "activeTranscribeTask", "uploadWatchdog", "recorder.reset("] where modeChange.contains(drop) {
        failures.append("handleModeChange() must not end a dictation by itself (\(drop)): only leaving Hands-Free does, in deactivateHandsFree()")
    }
    let leaving = body("deactivateHandsFree")
    for step in ["activeTranscribeTask?.cancel()", "recorder.stopEngine()"] where !leaving.contains(step) {
        failures.append("deactivateHandsFree() must call \(step): what Hands-Free heard is never typed in another mode")
    }

    // Said also while it still records: through 2.2.1 those words were dropped without a line. Before the
    // engine is stopped, which makes the recorder idle.
    if let told = leaving.range(of: "if activeTranscribeTask != nil || recorder.state == .recording { refuse(.handsFreeLeft) }"),
       let cancelled = leaving.range(of: "activeTranscribeTask?.cancel()"), let stopped = leaving.range(of: "recorder.stopEngine()") {
        if told.lowerBound > cancelled.lowerBound || told.lowerBound > stopped.lowerBound {
            failures.append("deactivateHandsFree() must say .handsFreeLeft before it cancels the transcription and stops the engine")
        }
    } else {
        failures.append("deactivateHandsFree() must refuse(.handsFreeLeft) for a dictation that is recorded or transcribed: its words are gone")
    }

    // MARK: Another key goes down during a hold

    // Early it was a shortcut and the recording is discarded, as #26 needs. Later the words are
    // kept, and never typed: with that key the user may already be in another app.
    let otherKey = body("holdToTalkCancel")
    if otherKey.range(of: #"case \.finishUntyped:[\s\S]*untypedReason = \.otherKeyPressed[\s\S]*finishAndTranscribe\(\)"#,
                      options: .regularExpression) == nil {
        failures.append("holdToTalkCancel() must finish a recording that HoldTiming.otherKey calls .finishUntyped, with untypedReason = .otherKeyPressed")
    }
    if otherKey.range(of: #"switch HoldTiming\.otherKey\(after: recordingAge\) \{\s*case \.discard:[\s\S]*recorder\.exportPCMFloat\(\)[\s\S]*recorder\.reset\(\)[\s\S]*case \.finishUntyped:"#,
                      options: .regularExpression) == nil {
        failures.append("holdToTalkCancel() must let HoldTiming.otherKey(after: recordingAge) decide, and drain and reset the recorder on .discard")
    }
    let ending = body("recordingEnds")
    if !ending.contains("recordingCap?.cancel()") || !ending.contains("defer { untypedReason = nil }") || !ending.contains("return untypedReason") {
        failures.append("recordingEnds() must cancel the cap and give untypedReason once")
    }
    for finish in ["finishAndTranscribe", "handsFreeFlushAndTranscribe"] {
        let finishing = body(finish)
        if !finishing.contains("let untyped = recordingEnds()") || !finishing.contains("untyped: untyped)") {
            failures.append("\(finish)() must end the recording with recordingEnds() and hand its reason on to the result")
        }
    }
    for handler in ["handlePushToTalkResult", "handleHandsFreeResult"] {
        let result = body(handler)
        guard let keep = result.range(of: "keepUntyped("), let insert = result.range(of: "insertText("),
              keep.lowerBound < insert.lowerBound, result.contains("untyped ??") else {
            failures.append("\(handler)() must keep an untyped text before it could be typed")
            continue
        }
    }

    // MARK: The cap, in every mode

    // Hands-Free ends a recording after a silence, which never comes once the room is louder than
    // it was when the noise was measured (a TV, a call): it recorded without end, then typed it
    // all and pressed Return.
    let cap = body("armRecordingCap")
    if cap.contains("!= .handsFree") || !cap.contains("handsFreeFlushAndTranscribe()") || !cap.contains("finishAndTranscribe()")
        || !cap.contains("untypedReason = .recordingTooLong") {
        failures.append("armRecordingCap() must end a recording in every mode, untyped (.recordingTooLong)")
    }
    if body("startHandsFreeRecording").range(of: #"startBuffering\(\)[\s\S]*armRecordingCap\(\)"#, options: .regularExpression) == nil {
        failures.append("startHandsFreeRecording() must arm the recording cap")
    }

    // MARK: A press while the last dictation is transcribed or typed

    // It starts no recording. Through 2.1.2 the only sign was a missing click: the user spoke to
    // nobody. A hold says so only once it is no shortcut any more; a tap of the toggle at once.
    let down = body("holdToTalkDown")
    if down.range(of: #"guard recorder\.state == \.idle, !isTyping else \{\s*if recorder\.state != \.recording \{ tellNotRecording\(after: HoldTiming\.dictationFrom\) \}\s*return"#,
                  options: .regularExpression) == nil {
        failures.append("holdToTalkDown() must tell of a hold that records nothing, after HoldTiming.dictationFrom")
    }
    for release in ["holdToTalkUp", "holdToTalkCancel"] {
        let ends = body(release)
        guard let cancel = ends.range(of: "notRecording?.cancel()"), let recording = ends.range(of: "guard recorder.state == .recording"),
              cancel.lowerBound < recording.lowerBound else {
            failures.append("\(release)() must cancel that line before it looks at the recorder: a shortcut or a tap asked for no recording")
            continue
        }
    }
    let tap = body("toggle")
    if tap.range(of: #"case \.idle:\s*guard !isTyping else \{ return refuse\(\.lastNotFinished\) \}"#, options: .regularExpression) == nil
        || tap.range(of: #"case \.uploading:\s*refuse\(\.lastNotFinished\)"#, options: .regularExpression) == nil {
        failures.append("toggle() must refuse(.lastNotFinished) while the last dictation is transcribed or typed")
    }
    // The last dictation is delivered a moment later: that must not wipe the line, nor the line
    // hide what is wrong with the delivery.
    if !body("insertText").contains("if showsDeliveryRefusal { clearDeliveryRefusal() }") {
        failures.append("insertText() must leave the line about a press alone (showsDeliveryRefusal)")
    }
    for handler in ["handlePushToTalkResult", "handleHandsFreeResult"] where !body(handler).contains("if let held, !self.showsDeliveryRefusal { self.refuse(held) }") {
        failures.append("\(handler)() must say why Return was not pressed, also over the line about a press (showsDeliveryRefusal)")
    }

    // MARK: It failed, took too long, or was stopped at the cap

    // Through 2.1.2 these set only `error`, which Settings shows and the overlay does not.
    for function in ["handlePushToTalkResult", "handleHandsFreeResult"] {
        let handler = body(function)
        if handler.range(of: #"case \.failure\(let \w+\):\s+transcriptionFailed\("#, options: .regularExpression) == nil {
            failures.append("\(function)() must hand a failure to transcriptionFailed(), which shows it in the overlay")
        }
        if !handler.contains("keepUntyped(") {
            failures.append("\(function)() must keep a text that is not typed with keepUntyped()")
        }
    }
    if !body("transcriptionFailed").contains("refuse(.notTranscribed)") {
        failures.append("transcriptionFailed() must refuse(.notTranscribed): the overlay shows it")
    }
    if !body("armUploadWatchdog").contains("refuse(.transcriptionTimedOut)") {
        failures.append("A transcription that ran out of time must refuse(.transcriptionTimedOut): the overlay shows it")
    }
    let keeping = body("keepUntyped")
    if !keeping.contains("lastTranscription = text") || !keeping.contains("refuse(") {
        failures.append("keepUntyped() must put the text in Recent Dictations (lastTranscription) and say why it was not typed (refuse)")
    }
    // The general rule: a message goes through showProblem, so that the overlay has it too. The
    // two others set `error` beside a line the overlay shows (the model's status, the refusal).
    func messages(in code: String) -> Int {
        let pattern = try! NSRegularExpression(pattern: #"(?<![\w.] )(?<![\w.])(self\.)?error = (?!nil\b)"#)
        return pattern.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code))
    }
    let allowed = ["showProblem", "transcriptionFailed", "prepareSTT"].reduce(0) { $0 + messages(in: body($1)) }
    if messages(in: code) != allowed || allowed < 2 {
        failures.append("DictationManager must show a problem with refuse() or showProblem(): a bare `error = …` reaches Settings only (\(messages(in: code)) found, \(allowed) allowed)")
    }
    // A model that never got ready takes the dictation with it, and its status is what the
    // overlay shows first. No watchdog: it is armed once the model is ready.
    if body("startTranscription").range(of: #"if case \.failure = result, self\.uploadWatchdog == nil \{ self\.dictationWentWithTheModel\(\) \}"#,
                                        options: .regularExpression) == nil {
        failures.append("startTranscription() must tell when the speech model never got ready and the dictation is lost with it")
    }
    for function in ["prepareSTT", "prewarmSTTIfNeeded"] where !body(function).contains("sttStatus = self.failureStatus(") {
        failures.append("\(function)() must say in the model's failure that a dictation was lost with it (failureStatus)")
    }

    // MARK: The microphone is not allowed

    // Allowed in System Settings with a terminal in front, it was not used until a window of the app
    // came to the front, and through 2.2.1 the press that recorded nothing said nothing.
    func file(_ name: String) -> String {
        let path = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/\(name)")
        return (try? String(contentsOf: path, encoding: .utf8)).map(swiftCodeOnly) ?? ""
    }
    let recorder = file("AudioRecorder.swift")
    if functionBody(named: "openMicrophone", in: recorder)?
        .range(of: #"^\s*if engine == nil \{ refreshPermission\(\) \}\s*guard micPermission else \{ return notOpened\(MicrophoneInput\.notAllowed\) \}"#,
               options: .regularExpression) == nil
        || functionBody(named: "notOpened", in: recorder)?.contains("engineError = problem") != true {
        failures.append("openMicrophone() must read the permission again and refuse with MicrophoneInput.notAllowed in engineError, which the overlay shows")
    }
    if !recorder.contains("didSet { if micPermission, engineError == MicrophoneInput.notAllowed { engineError = nil } }") {
        failures.append("the line that the microphone is not allowed must go once it is allowed")
    }
    // At once in Press-to-Talk. In Hold-to-Talk not before the press is no shortcut any more.
    if body("showMicrophoneProblem").range(of: #"if problem == MicrophoneInput\.notAllowed, interactionMode == \.holdToTalk \{\s*tellNotRecording\(after: HoldTiming\.dictationFrom, problem\)\s*\} else if [^{]*\{\s*showProblem\(problem\)"#,
                                           options: .regularExpression) == nil {
        failures.append("showMicrophoneProblem() must show a problem in the overlay, and after HoldTiming.dictationFrom in Hold-to-Talk when the microphone is not allowed")
    }
    // Every 2 s for as long as the app runs: only what is missing is read, and nothing is asked.
    let look = body("lookForMissingPermissions").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    if look != ["dispatchPrecondition(condition: .onQueue(.main))",
                "if !recorder.micPermission { recorder.refreshPermission() }",
                "if interactionMode == .handsFree, !keywordDetector.permissionGranted { keywordDetector.checkPermission() }"] {
        failures.append("lookForMissingPermissions() must read only a permission that is missing, and Speech Recognition only in Hands-Free")
    }
    if functionBody(named: "startPolling", in: file("AccessibilityManager.swift"))?.contains("self.onLook?()") != true
        || !file("AppDelegate.swift").contains("accessibilityManager.onLook = { [weak self] in self?.dictationManager.lookForMissingPermissions() }") {
        failures.append("the watch that looks for Accessibility every 2 s must look for the other missing permissions too")
    }
    for (name, code) in [("refreshPermission", recorder), ("checkPermission", file("KeywordDetector.swift"))]
    where functionBody(named: name, in: code)?.contains("request") != false {
        failures.append("\(name)() must only read the permission: the watch calls it")
    }
    return failures
}
