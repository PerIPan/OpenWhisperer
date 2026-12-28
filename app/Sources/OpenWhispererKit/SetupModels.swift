import Foundation

/// Whether the two models (speech and voice) are ready, what is still on its way, and what went
/// wrong: the bottom line of first-run setup, the menubar icon's hourglass, and the menu's first
/// line, which says what the hourglass waits for. "Ready" only when dictation and spoken replies
/// both work: the voice server runs as soon as its port is bound, long before the 219 MB voice
/// model is there, and through 2.1.1 setup called that ready.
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
    ///   - translation: the second model's files. While they come the normal model works, and
    ///     `speechLine` is about them; a download that broke off keeps nobody from dictating.
    ///   - voiceLine: `PocketReadiness.statusLine` for the selected voice's model.
    ///   - serverFailure: why the voice server does not run.
    public init(speechFailed: Bool, speechReady: Bool, speechLine: String?, translation: TranslationDownload,
                server: VoiceServerStatus, serverFailure: String,
                voice: PocketModelState, voiceLine: String) {
        var problems: [Problem] = []
        var working: [String] = []

        if speechFailed {
            problems.append(Problem(text: speechLine ?? "Speech model failed to load.", retry: .speechModel))
        } else if !speechReady {
            working.append(speechLine ?? "Preparing the speech model…")
        } else if translation == .running {
            working.append(speechLine ?? TranslationModelText.downloading(percent: nil))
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

    // MARK: - The menubar menu

    /// The menu's first line while something loads: the first of `working`, short enough for a
    /// menu. Nil when nothing loads. Through 2.2.1 the hourglass was the one state of the icon that
    /// the menu did not explain.
    public var menuLine: String? { working.first.map { Self.menuLine($0) } }

    /// The longest line; the menu is as wide as its longest item.
    public static let menuLineLimit = 60

    /// In front of the speech model's status while a finished recording waits for it.
    public static let dictationKept = "Your dictation is kept. "

    /// `status` in at most `limit` characters: without `dictationKept` (the menu says what loads,
    /// the overlay says the rest), without a remark in brackets at its end and the last full stop,
    /// then as many whole sentences from its start as fit. One that is too long alone ends in "…".
    public static func menuLine(_ status: String, limit: Int = menuLineLimit) -> String {
        var line = Substring(status)
        if line.hasPrefix(dictationKept) { line = line.dropFirst(dictationKept.count) }
        if line.hasSuffix(".") { line = line.dropLast() }
        if line.hasSuffix(")"), let remark = line.range(of: " (", options: .backwards) { line = line[..<remark.lowerBound] }
        guard line.count > limit else { return String(line) }
        // "One. Two… three": a sentence ends in its mark, before a space. The "…" stays.
        var whole: Substring?
        var from = line.startIndex
        while let end = line.range(of: #"[.…](?= )"#, options: .regularExpression, range: from..<line.endIndex) {
            let sentences = line[end.lowerBound] == "…" ? line[..<end.upperBound] : line[..<end.lowerBound]
            guard sentences.count <= limit else { break }
            whole = sentences
            from = end.upperBound
        }
        return whole.map(String.init) ?? line.prefix(limit - 1) + "…"
    }
}
