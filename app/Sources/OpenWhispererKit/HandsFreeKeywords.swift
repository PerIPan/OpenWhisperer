import Foundation

/// The decisions behind hands-free's two spoken commands: the start word ("initiate") starts a
/// recording, the stop phrase ("hold on") interrupts a spoken reply. `KeywordDetector` (app)
/// hears them through Apple's Speech framework; everything it decides is here, so it is tested.
///
/// **On-device only (2026-11-03).** Through 2.0.9 the detector set
/// `requiresOnDeviceRecognition = false` ("falls back to server if model not downloaded"), so
/// hands-free could stream the microphone — spoken replies included — to Apple. It now requires
/// on-device recognition, and Apple honours that only while `supportsOnDeviceRecognition` is
/// true, so `HandsFreeReadiness` refuses to start without it. There is no server fallback.
///
/// **The start word is ignored while a reply plays, and for `quietAfterReply` after.** A reply
/// that says "initiate" out loud must not start a recording of itself. A recognition session
/// keeps its whole transcript, so a session that heard the reply is never trusted with the
/// start word again; `DictationManager` replaces it once the quiet window closes.
public enum HandsFreeKeywords {
    public enum Keyword: Equatable, Sendable {
        /// The start word: start recording.
        case start
        /// The stop phrase: interrupt the reply and record.
        case stop
    }

    public static let defaultStartWord = "initiate"
    public static let stopPhrase = "hold on"

    /// Seconds after a reply stops playing during which the start word is still ignored —
    /// room echo and the recognizer's own lag outlast the last sample by a little.
    public static let quietAfterReply: TimeInterval = 1.0

    /// Lower-cased, punctuation removed — the form keywords are matched against.
    public static func normalize(_ heard: String) -> String {
        heard.lowercased().components(separatedBy: .punctuationCharacters).joined()
    }

    /// True when `keyword` appears in `text` as whole words ("initiate", not "initiating").
    /// An empty keyword matches nothing (a bare `\b\b` would match everything).
    public static func containsWholeWord(_ text: String, _ keyword: String) -> Bool {
        let word = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !word.isEmpty else { return false }
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: word))\\b"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    /// The command in a normalized transcript, if any. The start word wins when it is allowed
    /// (the old order); when it is not, it is skipped entirely, so an ignored "initiate" earlier
    /// in the transcript can never hide a "hold on" said after it.
    public static func detect(in text: String, startWord: String, startWordAllowed: Bool) -> Keyword? {
        if startWordAllowed && containsWholeWord(text, startWord) { return .start }
        if containsWholeWord(text, stopPhrase) { return .stop }
        return nil
    }

    /// Whether the start word may start a recording now.
    /// - Parameters:
    ///   - replyPlaying: a spoken reply (or a voice preview) is playing.
    ///   - replyEndedAt: when the last one stopped; nil if none has played.
    ///   - sessionStartedAt: when the current recognition session began listening. A session
    ///     that began before the quiet window closed may hold the reply's words in its
    ///     transcript, so it never gets the start word.
    public static func startWordAllowed(replyPlaying: Bool, replyEndedAt: Date?,
                                        sessionStartedAt: Date, now: Date,
                                        quiet: TimeInterval = quietAfterReply) -> Bool {
        if replyPlaying { return false }
        guard let replyEndedAt else { return true }
        let quietEnd = replyEndedAt.addingTimeInterval(quiet)
        return now >= quietEnd && sessionStartedAt >= quietEnd
    }

    /// When the running recognition session must be replaced so the start word works again,
    /// or nil when there is nothing to do. `startWordAllowed` refuses any session that began
    /// before the quiet window closed; without a replacement, "initiate" would stay dead until
    /// the next 45 s recycle.
    /// - Parameters:
    ///   - replyEndedAt: when the last reply stopped playing; nil if none has played.
    ///   - sessionStartedAt: when the running session began; nil when none runs.
    /// - Returns: the window's close while it is still open (the caller re-checks then), `now`
    ///   when it has closed and the running session began inside it, else nil.
    public static func freshSessionAt(replyEndedAt: Date?, sessionStartedAt: Date?, now: Date,
                                      quiet: TimeInterval = quietAfterReply) -> Date? {
        guard let replyEndedAt else { return nil }
        let quietEnd = replyEndedAt.addingTimeInterval(quiet)
        if now < quietEnd { return quietEnd }
        guard let sessionStartedAt, sessionStartedAt < quietEnd else { return nil }
        return now
    }
}

/// Whether hands-free may listen at all.
public enum HandsFreeReadiness: Equatable, Sendable {
    case ready
    /// Speech Recognition not granted yet (the detector waits for the grant).
    case needsPermission
    /// No recognizer for en-US, or it is momentarily unavailable.
    case recognizerUnavailable
    /// Apple's recognizer cannot run on this Mac without the network. Never started: Apple
    /// honours `requiresOnDeviceRecognition` only while `supportsOnDeviceRecognition` is true.
    case needsOnDeviceModel

    public static func evaluate(permissionGranted: Bool, recognizerExists: Bool,
                                supportsOnDevice: Bool, recognizerAvailable: Bool) -> Self {
        guard permissionGranted else { return .needsPermission }
        guard recognizerExists else { return .recognizerUnavailable }
        // Checked before availability: an online-only recognizer is "available" too.
        guard supportsOnDevice else { return .needsOnDeviceModel }
        guard recognizerAvailable else { return .recognizerUnavailable }
        return .ready
    }

    /// The block to show the user, if this state is one they can fix.
    public var block: HandsFreeBlock? {
        self == .needsOnDeviceModel ? .onDeviceModelMissing : nil
    }
}

/// Why hands-free is off although it is the chosen mode. The words live here so the overlay,
/// Settings and the menubar say the same thing.
public enum HandsFreeBlock: Equatable, Sendable {
    /// `supportsOnDeviceRecognition` is false: the on-device model is not on this Mac.
    case onDeviceModelMissing
    /// On-device sessions keep failing the moment they start (`KeywordSessionFailures`).
    case onDeviceRecognitionFailing

    /// The promise, word for word as the README states it.
    public static let noFallback = "Your voice is never sent to Apple's servers instead."

    /// How to get the model, word for word as the README states it. The path is Apple's own
    /// (Mac User Guide, "Use Dictation"): Keyboard → Dictation on, then Edit next to Languages.
    public static let modelSteps = "open System Settings → Keyboard, turn Dictation on, and add English (United States) to its languages"

    /// The one fix, shared by both reasons. Settings shows the Check Again button it names.
    public static let fix = "To get it: " + modelSteps + ". Then click Check Again."

    /// Short enough for the overlay's one status line.
    public var overlayText: String {
        switch self {
        case .onDeviceModelMissing: return "Hands-Free off: on-device speech model missing"
        case .onDeviceRecognitionFailing: return "Hands-Free off: on-device speech failed"
        }
    }

    /// The menubar item; it opens Settings → Dictation, where the explanation and Check Again are.
    public var menuTitle: String {
        switch self {
        case .onDeviceModelMissing: return "Hands-Free Off — Speech Model Missing…"
        case .onDeviceRecognitionFailing: return "Hands-Free Off — On-Device Speech Failed…"
        }
    }

    /// The full status, for Settings → Dictation.
    public var explanation: String {
        switch self {
        case .onDeviceModelMissing:
            return "Hands-Free is off. \"initiate\" and \"hold on\" are heard only by Apple's on-device speech model, and it is not on this Mac. " + Self.noFallback + " " + Self.fix
        case .onDeviceRecognitionFailing:
            return "Hands-Free is off. Apple's on-device speech model keeps failing to start. " + Self.noFallback + " " + Self.fix
        }
    }
}

/// Counts recognition sessions that fail right after starting. With on-device recognition
/// required, a missing model or Dictation turned off can surface as a session that errors at
/// once even though `supportsOnDeviceRecognition` said yes; restarting it forever would spin
/// at ~3 Hz and fill the log. `limit` such failures in a row stop hands-free.
public struct KeywordSessionFailures: Equatable, Sendable {
    /// A session that errors sooner than this, having heard nothing, counts as a failure.
    public static let quickSeconds: TimeInterval = 2
    /// Consecutive quick failures before giving up. Above one or two, so a stray error
    /// never turns hands-free off.
    public static let limit = 5

    public private(set) var consecutive = 0

    public init() {}

    /// A session ended in an error after `seconds`. Returns true when hands-free should stop.
    /// A session that heard speech, or ran a while, ended normally and clears the count.
    public mutating func sessionFailed(after seconds: TimeInterval, heardSpeech: Bool) -> Bool {
        if heardSpeech || seconds >= Self.quickSeconds {
            consecutive = 0
            return false
        }
        consecutive += 1
        return consecutive >= Self.limit
    }

    public mutating func reset() { consecutive = 0 }
}
