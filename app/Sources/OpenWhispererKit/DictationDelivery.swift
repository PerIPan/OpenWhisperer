import Foundation

/// What a finished dictation does with its text, once the trigger word is stripped.
///
/// With Auto-Submit on, saying only "send" (or "enter", "submit"…) strips to an empty text.
/// Through 2.1.0 that empty text still went through the whole insert: the accessibility write
/// replaced the selection with "" (a selected word was deleted), and `voice_turn` got the hash
/// of "", which no prompt can match, so the will-speak indicator stayed lit for nothing.
///
/// The rule (2.1.1): an empty text is not typed and writes no `voice_turn`, but a bare trigger
/// word still presses Enter, as it did in 2.1.0. That Enter goes through the same
/// "only when the target is in front" gate as any other. Hands-free never gets here with an
/// empty text: it skips it before typing.
public enum DictationDelivery {
    public struct Plan: Equatable, CustomStringConvertible {
        /// Insert the text (accessibility write, else typed keystrokes).
        public let typesText: Bool
        /// Write `voice_turn`, so the prompt hook can recognise this dictation.
        public let writesVoiceTurn: Bool
        /// Press Enter afterwards (Auto-Submit, or hands-free).
        public let pressesEnter: Bool

        public init(typesText: Bool, writesVoiceTurn: Bool, pressesEnter: Bool) {
            self.typesText = typesText
            self.writesVoiceTurn = writesVoiceTurn
            self.pressesEnter = pressesEnter
        }

        public var description: String {
            "types=\(typesText) voiceTurn=\(writesVoiceTurn) enter=\(pressesEnter)"
        }
    }

    /// - Parameters:
    ///   - text: the text to deliver, trigger word already stripped.
    ///   - submit: whether Enter follows (Auto-Submit on, or hands-free).
    public static func plan(text: String, submit: Bool) -> Plan {
        let hasText = !text.isEmpty
        return Plan(typesText: hasText, writesVoiceTurn: hasText, pressesEnter: submit)
    }
}
