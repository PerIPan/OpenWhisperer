import Foundation

/// The answer of `GET /v1/state`: what the app is doing now, for other programs on this Mac
/// (hcGUI asks once a second). They rely on the keys, so a key is never renamed or left out.
public struct StateReport {
    /// A dictation whose note was written in `voice_turns`, for the key `dictation`.
    public struct Dictation: Sendable, Equatable {
        /// When its note was written, in milliseconds since 1970. A new one is a new dictation.
        public let at: Int
        /// Enter is to be pressed after this text. A plan: the target may not come to the front.
        public let enter: Bool
        /// Nil: not known (yet). True: the whole text was handed over (macOS does not always tell
        /// whether the other app took it). False: not all of it, and its note is removed.
        public var typed: Bool?

        public init(writtenAt: Date, enter: Bool, typed: Bool? = nil) {
            at = Int(writtenAt.timeIntervalSince1970 * 1000)
            self.enter = enter
            self.typed = typed
        }

        fileprivate var fields: [String: Any] { ["at": at, "enter": enter, "typed": typed ?? NSNull()] }
    }

    private let fields: [String: Any]

    /// - Parameters:
    ///   - version: `CFBundleShortVersionString`; nil outside a packaged app, which reads "dev".
    ///   - recording: a dictation is under way, until its text is typed or dropped.
    ///   - speaking: a text sounds, is being synthesized or waits.
    ///   - muted: Mute Spoken Replies is on.
    ///   - autoSubmit, handsFree: either way the app presses Enter after a dictation (`submits`).
    ///   - storedFocus: the content of `auto_focus_app`, nil without one.
    ///   - dictation: the newest one whose note was written; nil until there was one.
    ///   - target: the app the newest dictation is typed into, App Focus or not, in the same form
    ///     (`FocusTarget.naming`); nil until there was one.
    public init(version: String?, recording: Bool, speaking: Bool, muted: Bool,
                autoSubmit: Bool, handsFree: Bool, storedFocus: String?, dictation: Dictation?, target: String?) {
        fields = [
            "app": "OpenWhisperer",
            "version": version.flatMap { $0.isEmpty ? nil : $0 } ?? "dev",
            "recording": recording,
            "speaking": speaking,
            "muted": muted,
            "submits": autoSubmit || handsFree,
            "focus": storedFocus.flatMap(FocusTarget.stored) ?? NSNull(),
            "dictation": dictation?.fields ?? NSNull(),
            "target": target ?? NSNull(),
        ]
    }

    public var json: Data {
        (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes]))
            ?? Data(#"{"error":"internal error"}"#.utf8)
    }

    /// Settings: right in every line of the stream (`StateReaders`), but a change of these alone sends
    /// none. A key that is not named here sends one.
    private static let quietKeys: Set<String> = ["submits", "focus"]

    /// Whether a reader of the stream who was last told `last` is to be told this.
    func isNews(after last: StateReport) -> Bool {
        func told(_ report: StateReport) -> NSDictionary {
            report.fields.filter { !Self.quietKeys.contains($0.key) } as NSDictionary
        }
        return !told(self).isEqual(told(last))
    }
}
