import Foundation

/// What the length of a hold says about it, in Hold-to-Talk. Times are in seconds, from the start
/// of the recording.
public enum HoldTiming {
    public enum OtherKey: Equatable, Sendable {
        /// The press was a shortcut (Ctrl+C with Ctrl as the trigger): nothing was dictated.
        case discard
        /// The user was dictating and touched a key. The words are transcribed and kept, but not
        /// typed: the key may have been a shortcut that led to another app.
        case finishUntyped
    }

    /// Up to here another key makes the press a shortcut. Through 2.1.2 there was no limit, and a
    /// key brushed after a minute of speech deleted all of it.
    public static let shortcutWindow = 2.0

    /// Another key went down when the recording was `age` old.
    public static func otherKey(after age: Double) -> OtherKey {
        age <= shortcutWindow ? .discard : .finishUntyped
    }

    /// A hold longer than this is meant as a dictation. A shorter one is a tap, or the start of a
    /// shortcut, and nobody waits for a word about it.
    public static let dictationFrom = 0.5
    public static func isMeantAsDictation(_ age: Double) -> Bool { age > dictationFrom }
}
