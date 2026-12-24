import Foundation

/// A dictation's text as it is typed into another app.
public enum TypedText {
    /// Without control characters, except newline and tab: a terminal takes the others as
    /// commands (Escape, Ctrl+C), not as text.
    public static func clean(_ text: String) -> String {
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: text.unicodeScalars.filter {
            $0 == "\n" || $0 == "\t" || $0.properties.generalCategory != .control
        })
        return String(kept)
    }

    /// UTF-16 units one key event carries. macOS drops what goes past about 20.
    public static let chunkLimit = 16

    /// `text` in the pieces one key event each carries. A Character is never cut: half of an
    /// emoji is no character at all. One longer than `limit` goes alone.
    public static func chunks(_ text: String, limit: Int = chunkLimit) -> [[UInt16]] {
        var chunks: [[UInt16]] = []
        var chunk: [UInt16] = []
        for character in text {
            let units = Array(character.utf16)
            if !chunk.isEmpty, chunk.count + units.count > limit {
                chunks.append(chunk)
                chunk = []
            }
            chunk += units
        }
        if !chunk.isEmpty { chunks.append(chunk) }
        return chunks
    }
}
