import Foundation

/// The name of who speaks: what a program sends as `from` beside a text for `/v1/audio/play`, made
/// fit for one line of the overlay ("From atlas").
///
/// The app cannot check a name. So it keeps what a name is written with, and drops what could make
/// it look like something else: a line break, a colon ("Not typed: …" is the app's), a picture such
/// as a warning sign, letters nobody sees, accents piled over the lines around it.
public enum SpeakerName {
    /// The most characters of a name; of a longer one the last is "…".
    public static let maxLength = 32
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
                // One with nothing under it would sit on the space, or on the app's own "From".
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
        guard name.count > maxLength else { return name }
        return name.prefix(maxLength - 1).trimmingCharacters(in: .whitespaces) + "…"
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
