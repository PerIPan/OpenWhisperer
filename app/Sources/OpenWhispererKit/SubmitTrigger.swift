import Foundation

/// Detects and strips a spoken "submit" phrase at the end of a transcript.
///
/// Return is pressed with or without one, so a phrase that stays costs nothing, while a real
/// last word that is cut changes the instruction ("Which file should I send?"). It is therefore
/// stripped only where it stands apart: as the whole utterance, as a sentence of its own
/// ("Fix the bug. Send it."), or after a comma ("Fix the bug, send."). "go ahead" is left after
/// a comma, where it is ordinary speech ("Yes, go ahead"). Everything else is returned as it is.
public enum SubmitTrigger {
    private static let afterComma = "send it|submit|enter|send"
    private static let ownSentence = "go ahead|" + afterComma
    private static let trailingMarks = "[.!?,…。！？，]*$"

    /// The space after an ASCII mark is required: "socket.send" is a name, not a sentence.
    private static let patterns = [
        "(?:^|\\s*[\\r\\n]\\s*|(?<=[.!?…])\\s+|(?<=[。！？])\\s*)(?:\(ownSentence))\(trailingMarks)",
        "\\s*(?:,\\s+|[，、]\\s*)(?:\(afterComma))\(trailingMarks)",
    ]

    public static func process(_ text: String) -> (cleaned: String, didMatch: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for pattern in patterns {
            if let match = trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                return (String(trimmed[..<match.lowerBound]), true)
            }
        }
        return (text, false)
    }
}
