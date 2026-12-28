import Foundation

/// Who speaks, in the Wave overlay: "atlas speaks" on a line under the wave, while a text that came
/// with a name is read aloud (the owner's words, 28 Dec 2026). Only the program that sent the text can
/// name its speaker (`SpeakerName`); without a name nothing is shown.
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

    /// What the app says behind the name. The overlay draws it as a text of its own, which a long name
    /// can't push out of view: a name never stands alone.
    public static let speaks = " speaks"

    /// The line under the wave.
    public static func line(_ name: String) -> String { name + speaks }

    /// The overlay's state in words, for its tooltip and VoiceOver, with the name in full: the line
    /// may have no room for all of it. The badge's own word stands in front, unless it is the one the
    /// line says already.
    public static func state(_ badge: OverlayBadge, callerName: String?) -> String {
        let word = badge.word.isEmpty ? "Ready" : badge.word
        guard let callerName else { return word }
        return badge == .speaking ? line(callerName) : "\(word). \(line(callerName))"
    }
}
