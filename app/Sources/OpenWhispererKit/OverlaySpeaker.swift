import Foundation

/// Who speaks, in the Wave overlay: "From atlas" under the wave, while a text that came with a name
/// is read aloud. Only the program that sent the text can name its speaker (`SpeakerName`); without
/// a name nothing is shown.
public enum OverlaySpeaker {
    /// The name to show now, or nil.
    /// - Parameters:
    ///   - callerName: the name that came with the text whose turn it is.
    ///   - reading: a text is being read aloud. A name whose text has not begun yet is not shown.
    ///   - recording: the row is the recording's: what the user does comes first.
    ///   - hasMessage: a message of the app stands in the wave's place. A name never shares the row
    ///     with one: it must not be taken for the app's own words.
    public static func shown(callerName: String?, reading: Bool, recording: Bool, hasMessage: Bool) -> String? {
        reading && !recording && !hasMessage ? callerName : nil
    }

    /// The line under the wave. The first word is always the app's: a name never stands alone.
    public static func line(_ name: String) -> String { "From \(name)" }

    /// The overlay's state in words, for its tooltip and VoiceOver, with the name in full: the line
    /// may have no room for all of it.
    public static func state(_ word: String, callerName: String?) -> String {
        callerName.map { "\(word), from \($0)" } ?? word
    }
}
