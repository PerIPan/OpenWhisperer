import Foundation

/// The name of who speaks: what a program sends as `from` beside a text for `/v1/audio/play`, made
/// fit for one line of the overlay ("atlas speaks").
///
/// The app cannot check a name. So it keeps what a name is written with, and drops what could make
/// it look like something else: a line break, a colon ("Not typed: …" is the app's), a picture such
/// as a warning sign, letters nobody sees, accents piled over the lines around it.
///
/// Letters and accents that look like a colon stay (U+A4FD, a tone letter: names in Lisu need it). What
/// keeps a name from passing for the app's own words is not this: " speaks" always stands behind it, in
/// view, and it is never shown beside a message (`OverlaySpeaker.speaks`, `.shown`).
public enum SpeakerName {
    /// The most characters of a name; of a longer one the last is "…".
    public static let maxLength = 32
    /// The most code points of a name, three for each character. Some letters join without end into what
    /// Swift counts as one character (U+1100, a Korean consonant), and a tooltip would hold all of them.
    private static let maxCodePoints = 3 * maxLength
    /// The most accents on one letter.
    private static let maxAccents = 2
    /// How many code points of a name are looked at. The rest is never read.
    private static let maxRead = 256

    /// Nil when no letter and no digit is left: then there is no name.
    public static func cleaned(_ raw: String?) -> String? {
        var kept = String.UnicodeScalarView()
        var accents = 0
        var isName = false
        for scalar in (raw ?? "").unicodeScalars.prefix(maxRead) {
            let kind = kind(of: scalar)
            switch kind {
            case .letterOrDigit, .sign:
                if kind == .letterOrDigit { isName = true }
                kept.append(scalar)
                accents = 0
            case .accent:
                // One with nothing under it would sit on the space, or on what stands in front of the name.
                guard accents < maxAccents, let last = kept.last, last != " " else { continue }
                kept.append(scalar)
                accents += 1
            case .invisible:
                continue
            case .other:
                if let last = kept.last, last != " " { kept.append(" ") }
                accents = 0
            }
        }
        guard isName else { return nil }
        let name = String(kept).trimmingCharacters(in: .whitespaces)
        guard name.count > maxLength || name.unicodeScalars.count > maxCodePoints else { return name }
        let start = name.prefix(maxLength - 1).unicodeScalars.prefix(maxCodePoints - 1)
        return String(start).trimmingCharacters(in: .whitespaces) + "…"
    }

    private enum Kind { case letterOrDigit, sign, accent, invisible, other }

    private static func kind(of scalar: Unicode.Scalar) -> Kind {
        let properties = scalar.properties
        // Before the letters: some that nobody sees count as letters (U+3164, the Hangul filler).
        if properties.isDefaultIgnorableCodePoint || properties.generalCategory == .format { return .invisible }
        switch properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return properties.isEmoji ? .other : .letterOrDigit   // U+2139, the information sign, counts as a letter
        case .decimalNumber:
            return .letterOrDigit
        case .nonspacingMark, .spacingMark:
            return .accent
        default:
            return scalar != ":" && ("!"..."~").contains(scalar) ? .sign : .other
        }
    }
}
