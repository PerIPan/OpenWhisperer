import Foundation

/// Who speaks, in the overlay: "atlas speaks" on a line under the wave, or under the bars of LED Bars,
/// while a text that came with a name is read aloud (the owner's words, 28 Dec 2026). Only the program
/// that sent the text can name its speaker (`SpeakerName`); without a name nothing is shown.
public enum OverlaySpeaker {
    /// The name to show now, or nil.
    /// - Parameters:
    ///   - callerName: the name that came with the text whose turn it is.
    ///   - style: the overlay's style. Two of them show a name (`OverlayStyle.showsCallerName`).
    ///   - reading: a text is being read aloud. A name whose text has not begun yet is not shown.
    ///   - recordingFor: seconds since the recording began, nil without one. The overlay is the
    ///     recording's then: what the user does comes first. But only one that has lasted as long as a
    ///     recording needs to bring the overlay on screen: with Ctrl as the key every Ctrl+C starts one
    ///     and cancels it, and the overlay would get lower and higher again by the name's line.
    ///   - hasMessage: the app has a message to show. A name never stands beside one: it must not be
    ///     taken for the app's own words.
    public static func shown(callerName: String?, style: OverlayStyle, reading: Bool, recordingFor: TimeInterval?,
                             hasMessage: Bool) -> String? {
        let records = recordingFor.map { $0 >= OverlayPresence.appearDelayForRecording } ?? false
        return style.showsCallerName && reading && !records && !hasMessage ? callerName : nil
    }

    /// What the app says behind the name. The overlay draws it as a text of its own, which a long name
    /// can't push out of view: a name never stands alone.
    public static let speaks = " speaks"

    /// The line under the wave, or under the bars.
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
