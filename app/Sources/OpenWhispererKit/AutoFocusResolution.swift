import Foundation

/// Where App Focus sends a dictation, decided from the saved `auto_focus_app` value and
/// the apps that are running.
///
/// Through 2.1.0 the app resolved this to an optional PID and fell back to the app that
/// was in front at key-down (`resolveAutoFocusPID() ?? pid`) whenever the chosen app was
/// not running — so the text was typed into that other app, and with Auto-Submit (or
/// hands-free, which always submits) Enter was pressed there too. `.notRunning` is now a
/// result of its own, and the caller refuses: nothing is typed and no Enter is pressed.
public enum AutoFocusResolution: Equatable {
    /// App Focus is off (no value saved, or only whitespace): type into the captured app.
    case off
    /// The chosen app is running with this PID.
    case running(pid: Int32)
    /// App Focus names an app that is not running. Never fall back to another app.
    case notRunning(FocusTarget)

    /// One running app, as much of it as the match needs.
    public struct RunningApp: Equatable {
        public let name: String?
        public let bundleID: String?
        /// The app bundle's file name without ".app" ("Visual Studio Code" for VS Code,
        /// whose display name is "Code").
        public let bundleName: String?
        public let pid: Int32

        public init(name: String?, bundleID: String?, bundleName: String? = nil, pid: Int32) {
            self.name = name
            self.bundleID = bundleID
            self.bundleName = bundleName
            self.pid = pid
        }
    }

    /// Resolve a saved `auto_focus_app` value against the running apps. A tagged bundle id
    /// matches exactly. A bare name matches, in this order: a display name exactly, a
    /// display name as a prefix ("Code" finds "Code - Insiders", #17) — both as in 2.1.0 —
    /// then, ignoring case, a display name or the app bundle's file name ("ghostty" finds
    /// Ghostty, "Visual Studio Code" finds Code). The last two are new: 2.1.0 fell back to
    /// the app in front when a name matched nothing, so a Custom name typed loosely still
    /// "worked" by accident; with that fallback gone it would block every dictation.
    public static func resolve(stored: String?, running: [RunningApp]) -> AutoFocusResolution {
        let value = (stored ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return .off }
        let target = FocusTarget.parse(value)
        switch target {
        case .bundleID(let bid):
            if let app = running.first(where: { $0.bundleID == bid }) {
                return .running(pid: app.pid)
            }
        case .name(let name):
            if let app = running.first(where: { $0.name == name }) {
                return .running(pid: app.pid)
            }
            if let app = running.first(where: { ($0.name ?? "").hasPrefix(name) }) {
                return .running(pid: app.pid)
            }
            if let app = running.first(where: {
                $0.name?.caseInsensitiveCompare(name) == .orderedSame
                    || $0.bundleName?.caseInsensitiveCompare(name) == .orderedSame
            }) {
                return .running(pid: app.pid)
            }
        }
        return .notRunning(target)
    }
}

/// Why a dictation was not transcribed, not typed, or typed but not sent. One source for the wording,
/// shown in the overlay's status line and in Settings → Dictation.
///
/// A dictation that did not (all) reach the app can be found in the menubar's Recent
/// Dictations, and `status(kept:)` says so.
public enum DeliveryRefusal: Equatable {
    /// App Focus names an app that is not running.
    case focusAppNotOpen(appName: String)
    /// The app the dictation started in quit before the text was ready.
    case targetQuit
    /// A window of Open Whisperer is in front, and no other app was in front before it, or that one
    /// has quit.
    case noAppToTypeInto
    /// The target never came to the front, and the only way left to type was keystrokes
    /// to the front app. Nothing typed.
    case notInFront(appName: String)
    /// The text went into the target (Accessibility), but it never came to the front,
    /// so Return was not pressed: it would have gone to another app.
    case notSubmitted(appName: String)
    /// A bare trigger word ("send" with Auto-Submit): nothing to type, and the target never
    /// came to the front, so Return was not pressed either.
    case enterNotPressed(appName: String)
    /// The target left the front while the text was being typed. The rest was not typed, and
    /// Return was not pressed.
    case partlyTyped(appName: String)
    /// A menu of Open Whisperer was open, or the pointer held one of its windows (an edge of the overlay):
    /// the keys would have gone into the menu. What was not typed then.
    case openWhispererInUse(DeliveryRoute.Keys)
    /// Open Whisperer does not have the Accessibility permission, without which it posts no keys
    /// (after an update, for example). `inPart`: it was taken away while the text was being typed;
    /// the beginning is in the app, the rest was not typed.
    case typingNotAllowed(inPart: Bool)
    /// macOS made no key event though Open Whisperer is allowed. Not seen so far. `inPart` as above.
    case typingFailed(inPart: Bool)
    /// The recording held no speech, or the speech model found none.
    case nothingHeard
    /// A part before the end could not be transcribed. Nothing typed: the hole would not show.
    case partMissing
    /// Only the last part could not be transcribed. Typed, but never sent unfinished.
    case endMissing
    /// The speech model took longer than `TranscriptionBudget.longWait` to get ready.
    case modelWasSlow
    /// The microphone went away and none could be opened: the recording ends there. Typed,
    /// but never sent unfinished.
    case microphoneStopped
    /// Another key went down late in a hold (`HoldTiming`). Transcribed, never typed.
    case otherKeyPressed
    /// The recording reached `RecordingCap`. Transcribed, never typed: nobody is watching.
    case recordingTooLong
    /// The trigger key was pressed while the dictation before was still transcribed or typed:
    /// that press records nothing.
    case lastNotFinished
    /// The speech model failed on the whole recording, or could not be loaded.
    case notTranscribed
    /// The transcription ran past its `TranscriptionBudget`.
    case transcriptionTimedOut
    /// Hands-Free was left, or blocked, while a dictation was recorded or transcribed: its text is
    /// dropped, so that it can't be typed into another app.
    case handsFreeLeft

    public var message: String {
        switch self {
        case .focusAppNotOpen(let name): return "Not typed: \(name) is not open (App Focus)."
        case .targetQuit: return "Not typed: the app you dictated into has quit."
        case .noAppToTypeInto: return "Not typed: no app to type into."
        case .notInFront(let name): return "Not typed: \(name) did not come to the front."
        case .notSubmitted(let name): return "Typed, not sent: \(name) did not come to the front."
        case .enterNotPressed(let name): return "Not sent: \(name) did not come to the front."
        case .partlyTyped(let name): return "Typed only in part: \(name) is no longer in front."
        case .openWhispererInUse(.firstText): return "Not typed: \(Self.inUse)."
        case .openWhispererInUse(.moreText): return "Typed only in part: \(Self.inUse)."
        case .openWhispererInUse(.enter(afterText: true)): return "Typed, not sent: \(Self.inUse)."
        case .openWhispererInUse(.enter(afterText: false)): return "Not sent: \(Self.inUse)."
        case .typingNotAllowed(inPart: false): return "Not typed: Open Whisperer is not allowed in \(Self.permissionPane)."
        case .typingNotAllowed(inPart: true): return "Typed only in part: Open Whisperer is no longer allowed in \(Self.permissionPane)."
        case .typingFailed(inPart: false): return "Not typed: macOS made no key event."
        case .typingFailed(inPart: true): return "Typed only in part: macOS made no key event for the rest."
        case .nothingHeard: return "Nothing heard."
        case .partMissing: return "Not typed: a part of the dictation could not be transcribed."
        case .endMissing: return "Typed, not sent: the last part could not be transcribed."
        case .modelWasSlow: return "Not sent: the speech model took several minutes to get ready."
        case .microphoneStopped: return "Typed, not sent: the microphone stopped during the recording."
        case .otherKeyPressed: return "Not typed: another key was pressed during the recording."
        case .recordingTooLong: return "Not typed: the recording was stopped after \(Int(RecordingCap.seconds / 60)) minutes."
        case .lastNotFinished: return "Not recording: the last dictation was not finished yet."
        case .notTranscribed: return "Not transcribed: the speech model failed. \(Self.lost)"
        case .transcriptionTimedOut: return "Not transcribed: the speech model took too long. \(Self.lost)"
        case .handsFreeLeft: return "Not transcribed: Hands-Free was switched off before the text was ready. \(Self.lost)"
        }
    }

    /// True for the menu and for the overlay held by an edge: the app can't tell the two apart.
    static let inUse = "a menu or a window of Open Whisperer was in use"

    /// The list of apps that may type. System Settings has another pane called Accessibility, in its
    /// sidebar: that one lists no apps.
    static let permissionPane = "System Settings, Privacy & Security, Accessibility"

    /// Where a dictation that was not typed can be found.
    public static let whereKept = "It is in Recent Dictations, in the menu bar."

    /// A dictation without a transcription is gone: the recording is not kept.
    static let lost = "The dictation is lost."

    /// The speech model's own failure message, when a dictation that waited for the model went
    /// with it: the overlay shows that message before any refusal.
    public static func withLostDictation(_ modelFailure: String) -> String {
        modelFailure.hasPrefix(lost) ? modelFailure : lost + " " + modelFailure
    }

    /// The line to show: `message`, and where the text is when it did not all reach the app.
    /// `kept` is false when there was no text to keep (a bare "send", nothing transcribed).
    public func status(kept: Bool = true) -> String {
        switch self {
        case .focusAppNotOpen, .targetQuit, .noAppToTypeInto, .notInFront, .partlyTyped, .partMissing,
             .otherKeyPressed, .recordingTooLong, .typingNotAllowed, .typingFailed,
             .openWhispererInUse(.firstText), .openWhispererInUse(.moreText):
            return kept ? message + " " + Self.whereKept : message
        case .notSubmitted, .enterNotPressed, .openWhispererInUse(.enter), .nothingHeard, .endMissing, .modelWasSlow, .microphoneStopped,
             .lastNotFinished, .notTranscribed, .transcriptionTimedOut, .handsFreeLeft:
            return message
        }
    }

    /// Seconds the overlay keeps the line before it clears by itself. A new recording or
    /// a dictation that is delivered clears it sooner. Long enough to read; short enough
    /// that it never stands in for Hands-Free's "Listening…" for long.
    public static let overlaySeconds: Double = 8
}
