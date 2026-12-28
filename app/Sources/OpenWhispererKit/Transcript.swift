import Foundation

/// What the pieces of one dictation add up to.
///
/// A piece the speech model failed on used to vanish without a word. A text with a hole in it
/// must not be typed: the reader cannot tell. One that only lacks its end still reads as what
/// it is, so it is typed, but never sent.
public struct Transcript: Equatable, Sendable, PrintsNoText {
    public enum Missing: Equatable, Sendable { case nothing, end, middle }

    public let text: String
    public let missing: Missing

    public var description: String { "dictation of \(text.count) characters, missing: \(missing)" }

    public init(text: String, missing: Missing) {
        self.text = text
        self.missing = missing
    }

    /// `pieces` in spoken order; nil is a piece that could not be transcribed.
    public init(pieces: [String?]) {
        let heard = pieces.count - pieces.reversed().prefix { $0 == nil }.count
        let text = pieces.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .reduce("", Self.join)
        self.text = text
        if heard == pieces.count, !pieces.contains(nil) {
            missing = .nothing
        } else {
            missing = text.isEmpty || pieces.prefix(heard).contains(nil) ? .middle : .end
        }
    }

    /// With a space, except between two characters of a script that writes none.
    private static func join(_ left: String, _ right: String) -> String {
        guard let last = left.unicodeScalars.last, let first = right.unicodeScalars.first else {
            return left + right
        }
        return left + (writtenWithoutSpaces(last) && writtenWithoutSpaces(first) ? "" : " ") + right
    }

    /// Thai, Lao, Burmese, Khmer, Chinese and Japanese, their punctuation included.
    private static func writtenWithoutSpaces(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, 0x2E80...0x9FFF,
             0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x3FFFF:
            return true
        default:
            return false
        }
    }
}
