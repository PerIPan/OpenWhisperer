import Foundation

/// The bottom line of first-run setup: whether the two models (speech and voice) are ready, what
/// is still on its way, and what went wrong. "Ready" only when dictation and spoken replies both
/// work: the voice server runs as soon as its port is bound, long before the 219 MB voice model
/// is there, and through 2.1.1 setup called that ready.
public struct SetupModels: Equatable, Sendable {
    /// What Try Again starts again.
    public enum Retry: Sendable, Equatable { case speechModel, voiceServer, voiceModel }

    public struct Problem: Equatable, Sendable {
        public let text: String
        public let retry: Retry

        public init(text: String, retry: Retry) {
            self.text = text
            self.retry = retry
        }
    }

    public let problems: [Problem]
    /// One line per model still on its way.
    public let working: [String]

    public var isReady: Bool { problems.isEmpty && working.isEmpty }

    /// - Parameters:
    ///   - speechLine: the speech model's own status, with its download percentage or failure.
    ///   - voiceLine: `PocketReadiness.statusLine` for the selected voice's model.
    ///   - serverFailure: why the voice server's last start failed.
    public init(speechFailed: Bool, speechReady: Bool, speechLine: String?,
                server: VoiceServerStatus, serverFailure: String,
                voice: PocketModelState, voiceLine: String) {
        var problems: [Problem] = []
        var working: [String] = []

        if speechFailed {
            problems.append(Problem(text: speechLine ?? "Speech model failed to load.", retry: .speechModel))
        } else if !speechReady {
            working.append(speechLine ?? "Preparing the speech model…")
        }

        switch server {
        case .error:
            problems.append(Problem(
                text: serverFailure + " Replies are not spoken. The port can be changed in Settings → Advanced.",
                retry: .voiceServer))
        case .stopped:
            problems.append(Problem(text: "The voice server is stopped. Replies are not spoken.",
                                    retry: .voiceServer))
        case .starting, .running:
            break
        }

        if voice.isProblem {
            problems.append(Problem(text: voiceLine + ". Replies are not spoken.", retry: .voiceModel))
        } else if voice.isWorking {
            working.append(voiceLine)
        } else if server == .starting {
            working.append("Starting the voice server…")
        }

        self.problems = problems
        self.working = working
    }
}
