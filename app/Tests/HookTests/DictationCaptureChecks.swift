import Foundation

/// How the app records: microphone, trigger key, Hands-Free and the debug log. None of it runs
/// here (no microphone, no screen), so the source is checked, comments stripped. The decisions
/// are in Kit and tested there.
func dictationCaptureFailures() -> [String] {
    var failures: [String] = []
    let app = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    let files = swiftFiles(in: app)
    func code(_ name: String) -> String { files.first { $0.name == name }?.code ?? "" }
    func body(_ function: String, _ file: String) -> String {
        guard let body = functionBody(named: function, in: code(file)) else {
            failures.append("\(file): func \(function)() not found")
            return ""
        }
        return body
    }
    /// The files that hold `text`, and how often.
    func uses(of text: String) -> [String: Int] {
        var found: [String: Int] = [:]
        for file in files {
            let count = file.code.components(separatedBy: text).count - 1
            if count > 0 { found[file.name, default: 0] += count }
        }
        return found
    }

    // MARK: No microphone

    // Without an input installTap raises an Objective-C exception, which ends the app.
    let open = body("openEngine", "AudioRecorder.swift")
    if let check = open.range(of: "guard MicrophoneInput.isConnected("),
       let tap = open.range(of: ".installTap(") {
        if !(open.range(of: "inputNode.inputFormat(forBus: 0)").map { $0.lowerBound < check.lowerBound } ?? false) {
            failures.append("openEngine() must check the input node's inputFormat: its outputFormat looks usable without a microphone")
        }
        if check.lowerBound > tap.lowerBound {
            failures.append("openEngine() must check MicrophoneInput.isConnected before installTap")
        }
    } else {
        failures.append("openEngine() must check MicrophoneInput.isConnected and then install the tap")
    }
    if (uses(of: ".installTap(")["AudioRecorder.swift"] ?? 0) != 1 {
        failures.append("AudioRecorder must install its tap in one place, openEngine()")
    }
    // By itself the converter takes no channel at all of an input with three or more (channelMap [-1]):
    // zeros, no error, and a wave that moves, as it is measured on the first channel.
    if open.range(of: #"guard let conv = AVAudioConverter\(from: hwFormat, to: targetFormat\) else \{[^\n]*\n[^\n]*\n\s*return "[^"\n]*"\s+\}\s+conv\.channelMap = \[0\]\s"#,
                  options: .regularExpression) == nil || uses(of: ".channelMap") != ["AudioRecorder.swift": 1] {
        failures.append("openEngine() must take the input's first channel (conv.channelMap = [0]) right after it made the converter: "
            + "a microphone with three or more channels records silence otherwise")
    }
    for start in ["startRecording", "startListening", "startBuffering", "resumeListening"] {
        let starting = body(start, "AudioRecorder.swift")
        guard let opened = starting.range(of: "openMicrophone() else { return false }"),
              let state = starting.range(of: "state = .") else {
            failures.append("AudioRecorder.\(start)() must return false when openMicrophone() does")
            continue
        }
        if state.lowerBound < opened.lowerBound {
            failures.append("AudioRecorder.\(start)() must not change its state before the microphone is open")
        }
    }

    // MARK: Another microphone, and waking up

    for event in [".AVAudioEngineConfigurationChange", "kAudioHardwarePropertyDefaultInputDevice", "NSWorkspace.didWakeNotification"]
    where !code("AudioRecorder.swift").contains(event) {
        failures.append("AudioRecorder must watch \(event)")
    }
    for function in ["openEngine", "closeEngine", "reopenMicrophone"]
    where body(function, "AudioRecorder.swift").contains("pcmBuffers = ") {
        failures.append("AudioRecorder.\(function)() must keep what was recorded (pcmBuffers)")
    }
    let lost = body("handleInputChange", "DictationManager.swift")
    if !lost.contains("recordingCutShort = true")
        || !body("heldEnter", "DictationManager.swift").contains("if recordingCutShort { return .microphoneStopped }") {
        failures.append("A recording that lost its microphone must be typed without Enter, and say so (.microphoneStopped)")
    }

    // MARK: The trigger key with the mouse

    let watched = code("HotkeyManager.swift")
    for event in [".keyDown", ".leftMouseDown", ".rightMouseDown", ".otherMouseDown", ".scrollWheel"]
    where watched.range(of: #"watched: NSEvent\.EventTypeMask = \[[^\]]*\"# + event + #"\b"#, options: .regularExpression) == nil {
        failures.append("HotkeyManager must watch \(event): with the trigger held it is a shortcut, not dictation")
    }
    if watched.components(separatedBy: "matching: Self.watched").count - 1 != 2 {
        failures.append("Both monitors of HotkeyManager must match Self.watched")
    }
    if !watched.contains("isMomentum: !event.momentumPhase.isEmpty") {
        failures.append("HotkeyManager must tell the state machine about momentum: a coasting trackpad must not cancel a dictation")
    }
    // `postKey` marks what the app types itself; the state machine (Kit, tested) ignores that mark.
    if watched.range(of: #"case \.keyDown:\s+dispatch\(machine\.otherKeyDown\(mark: event\.cgEvent\?\.getIntegerValueField\(\.eventSourceUserData\) \?\? 0\)\)\s+case "#,
                     options: .regularExpression) == nil {
        failures.append("HotkeyManager must hand the state machine the mark of each key: the app's own typing is no shortcut")
    }
    // A key the app types has no modifier since 2.3.0, and macOS takes a posted key's flags for the session's:
    // the poll counts the trigger as held while either state says so. Never by the hardware's state alone
    // (a trigger key pressed by a remapping tool is in the session's only).
    // The whole function, statement by statement (comments are stripped): the key's own family flag, asked of
    // the session first and of the hardware only then, nothing negated, no way out before it, and the event
    // handed on. The first cut of this check passed `.contains(.control)`, a `!` before the expression and a
    // missing `dispatch(event)`.
    let pollShape = #"^\s*guard machine\.isDown else \{ stopReleasePoll\(\); return \}\s+"#
        + #"let held = \[CGEventSourceStateID\.combinedSessionState, \.hidSystemState\]\.contains \{\s+"#
        + #"NSEvent\.ModifierFlags\(rawValue: UInt\(CGEventSource\.flagsState\(\$0\)\.rawValue\)\)\.contains\(pttKey\.familyFlag\)\s+"#
        + #"\}\s+let event = machine\.poll\(held: held\)\s+if !machine\.isDown \{\s+stopReleasePoll\(\)\s+"#
        + #"os_log\([\s\S]*?\)\s+\}\s+dispatch\(event\)\s*$"#
    if let poll = functionBody(named: "pollRelease", in: watched) {
        if poll.range(of: pollShape, options: .regularExpression) == nil {
            failures.append("pollRelease must count the trigger as held when the session's state or the hardware's says so (its family flag, the session asked first), and hand the event on: the app's own typed keys clear the session's")
        }
    } else {
        failures.append("HotkeyManager.pollRelease not found")
    }
    if watched.components(separatedBy: "startReleasePoll()").count - 1 < 2 {
        failures.append("A press of the trigger must start the release poll (startReleasePoll): a release under secure input is found by it alone")
    }
    if watched.range(of: #"case \.upAfterMouse:\s+stopReleasePoll\(\)\s+onKeyUp\?\(\)\s+case "#, options: .regularExpression) == nil {
        failures.append("A release after a late click or scroll must finish hold-to-talk (onKeyUp) and not toggle the other modes")
    }

    // MARK: Hands-Free

    if body("handsFreeFlushAndTranscribe", "DictationManager.swift").contains("targetPID") {
        failures.append("handsFreeFlushAndTranscribe() must not read targetPID, which every press of the trigger key sets: use the app the recording started in")
    }
    if body("startHandsFreeRecording", "DictationManager.swift").range(
        of: #"captureTargetApp\(\)\s+recordingTarget = targetPID"#, options: .regularExpression) == nil {
        failures.append("startHandsFreeRecording() must keep the app the recording starts in")
    }
    if !body("deactivateHandsFree", "DictationManager.swift").contains("bargedIn = false") {
        failures.append("deactivateHandsFree() must clear bargedIn")
    }
    let detector = code("KeywordDetector.swift")
    if detector.range(of: #"onKeywordDetected\?\(\.holdOn\)\s+if isRunning \{ restart\(\) \}"#, options: .regularExpression) == nil {
        failures.append("After \"hold on\" the detector may start again only while it still runs: the callback stops it for the recording")
    }

    // Speech Recognition is asked for only when Hands-Free is switched on.
    if uses(of: ".requestAuthorization") != ["KeywordDetector.swift": 1]
        || !body("requestPermission", "KeywordDetector.swift").contains("SFSpeechRecognizer.requestAuthorization") {
        failures.append("Speech Recognition must be asked for only in KeywordDetector.requestPermission()")
    }
    if uses(of: ".requestPermission()") != ["DictationManager.swift": 1]
        || !body("activateHandsFree", "DictationManager.swift").contains("keywordDetector.requestPermission()") {
        failures.append("Only activateHandsFree() may ask for Speech Recognition: no other mode needs it")
    }

    // MARK: `recording` of GET /v1/state

    // Read from the recorder and `isTyping` whenever one of them changes. A second writer, for one
    // ending of a dictation, is how it would stay "recording" after another.
    let dictation = code("DictationManager.swift")
    let publish = body("publishDictating", "DictationManager.swift")
    if uses(of: "dictating.withLock { $0 =") != ["DictationManager.swift": 1]
        || publish.range(of: #"DispatchQueue\.main\.async \{[\s\S]*let now = self\.dictationUnderWay\s+Self\.dictating\.withLock \{ \$0 = now \}"#,
                         options: .regularExpression) == nil {
        failures.append("Only publishDictating() may write `dictating`, from dictationUnderWay, in the main queue's next turn")
    }
    for (what, observer) in [
        ("isTyping", #"var isTyping = false \{\s*didSet \{\s*publishDictating\(\)"#),
        ("handsFreeWait", #"var handsFreeWait: HandsFreeWait\? \{ didSet \{ publishDictating\(\) \} \}"#),
        ("the recorder's state", #"recorder\.\$state\.sink \{ \[weak self\] _ in self\?\.publishDictating\(\) \}"#),
    ] where dictation.range(of: observer, options: .regularExpression) == nil {
        failures.append("DictationManager must call publishDictating() whenever \(what) changes: dictationUnderWay reads it")
    }
    if dictation.range(of: #"var dictationUnderWay: Bool \{\s*if isTyping \{ return true \}\s*switch recorder\.state \{"#
        + #"\s*case \.recording, \.uploading: return handsFreeWait != \.microphone\s*case \.idle, \.listening: return false"#,
                       options: .regularExpression) == nil {
        failures.append("dictationUnderWay must be true while typing, recording and transcribing, and false while hands-free only listens or has no microphone")
    }

    // MARK: The debug log

    let writers = uses(of: "paste_debug.log").keys.filter { !["Diagnostics.swift", "AdvancedTab.swift"].contains($0) }
    if writers != ["DebugLog.swift"] {
        failures.append("Only DebugLog may write paste_debug.log, so that its size limit always applies; found in: \(writers.sorted())")
    }
    if !body("applicationDidFinishLaunching", "AppDelegate.swift").contains("DebugLog.removeHeardText()") {
        failures.append("AppDelegate must delete at launch what Hands-Free heard and logged through 2.1.1")
    }
    return failures
}
