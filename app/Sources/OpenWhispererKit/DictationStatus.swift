/// What dictation does now, as Settings → Dictation says it: one line with a dot in front.
///
/// Through 2.2.1 the line looked at the recorder only, and read "Ready" while the speech model was
/// still being downloaded or had failed to load.
public enum DictationStatus: Equatable, Sendable {
    /// Hands-Free is the mode and can't listen: blocked (`HandsFreeBlock`), or without a working
    /// microphone.
    case handsFreeOff
    case calibrating
    /// A reply, or a voice preview, is read aloud.
    case playing
    case recording
    /// The speech model is not there yet. What was dictated meanwhile waits for it.
    case modelLoading
    case modelFailed
    case transcribing
    case listening
    case ready(replyCanBeSpoken: Bool)

    /// The speech model comes before every state that needs it. A recording does not: it is made
    /// without the model.
    public static func current(recorder: OverlayBadge.Recorder, handsFreeOff: Bool, calibrating: Bool,
                               playing: Bool, speechFailed: Bool, speechReady: Bool,
                               replyCanBeSpoken: Bool) -> DictationStatus {
        if handsFreeOff { return .handsFreeOff }
        if calibrating { return .calibrating }
        if playing { return .playing }
        if recorder == .recording { return .recording }
        if speechFailed { return .modelFailed }
        if !speechReady { return .modelLoading }
        switch recorder {
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .listening: return .listening
        case .idle: return .ready(replyCanBeSpoken: replyCanBeSpoken)
        }
    }

    public var label: String {
        switch self {
        case .handsFreeOff: return "Hands-Free off"
        case .calibrating: return "Calibrating…"
        case .playing: return "Playing…"
        case .recording: return "Recording…"
        case .modelLoading: return "Loading the speech model…"
        case .modelFailed: return "Speech model failed to load"
        case .transcribing: return "Transcribing…"
        case .listening: return "Listening…"
        case .ready(let replyCanBeSpoken): return replyCanBeSpoken ? "Ready · next reply can be spoken" : "Ready"
        }
    }

    /// What the dot in front of the line stands for; the app has the colours.
    public enum Dot: Sendable { case live, recording, playing, waiting }

    public var dot: Dot {
        switch self {
        case .handsFreeOff, .modelLoading, .modelFailed, .transcribing: return .waiting
        case .recording: return .recording
        case .playing: return .playing
        case .calibrating, .listening, .ready: return .live
        }
    }
}
