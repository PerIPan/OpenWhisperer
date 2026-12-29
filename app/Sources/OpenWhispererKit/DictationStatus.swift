/// What dictation does now, as Settings → Dictation says it: one line with a dot in front.
///
/// Through 2.2.1 the line looked at the recorder only, and read "Ready" while the speech model was
/// still being downloaded or had failed to load.
///
/// The overlay's badge says the same thing with a sign, so words and colour follow its rule: through
/// 2.2.1 the dot was green for listening and gold for speaking, the reverse of the overlay's.
public enum DictationStatus: Equatable, Sendable {
    /// Hands-Free is the mode and can't listen: blocked (`HandsFreeBlock`), or without a working
    /// microphone.
    case handsFreeOff
    case calibrating
    case recording
    /// The speech model is not there yet. What was dictated meanwhile waits for it.
    case modelLoading
    case modelFailed
    case transcribing
    /// The microphone is open for the Hands-Free words, also while a reply is read aloud.
    case listening
    /// A reply, or a voice preview, is read aloud.
    case speaking
    case ready(replyCanBeSpoken: Bool)

    /// The order is the badge's (`OverlayBadge.current`): a recording, which is made without the speech
    /// model, then the model, then what is left.
    public static func current(recorder: OverlayBadge.Recorder, handsFreeOff: Bool, calibrating: Bool,
                               playing: Bool, speechFailed: Bool, speechReady: Bool,
                               replyCanBeSpoken: Bool) -> DictationStatus {
        if handsFreeOff { return .handsFreeOff }
        if calibrating { return .calibrating }
        if recorder == .recording { return .recording }
        if speechFailed { return .modelFailed }
        if !speechReady { return .modelLoading }
        switch OverlayBadge.current(recorder: recorder, speaking: playing, hasStatus: false, statusIsError: false) {
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .listening: return .listening
        case .speaking: return .speaking
        case .idle, .loading, .problem: return .ready(replyCanBeSpoken: replyCanBeSpoken)
        }
    }

    public var label: String {
        switch self {
        case .handsFreeOff: return "Hands-Free off"
        case .calibrating: return "Calibrating…"
        case .recording: return "Recording…"
        case .modelLoading: return "Loading the speech model…"
        case .modelFailed: return "Speech model failed to load"
        case .transcribing: return "Transcribing…"
        case .listening: return "Listening…"
        case .speaking: return "Speaking…"
        case .ready(let replyCanBeSpoken): return replyCanBeSpoken ? "Ready · next reply can be spoken" : "Ready"
        }
    }

    /// The colour of the dot in front of the line: the overlay's for the same state. A model that failed
    /// is not red, as its badge is there: a dot has no symbol, and red alone says that something is
    /// recorded.
    public func colour(recorder: OverlayBadge.Recorder, reading: Bool) -> KeyPath<OWPalette, UInt32> {
        switch self {
        case .handsFreeOff, .modelLoading, .modelFailed: return \.warn
        case .calibrating, .recording, .transcribing, .listening, .speaking, .ready:
            return OverlayBadge.colour(recorder: recorder, reading: reading)
        }
    }
}
