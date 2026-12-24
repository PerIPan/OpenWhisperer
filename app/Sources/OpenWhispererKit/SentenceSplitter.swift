import Foundation

/// Splits spoken text (the markdown-stripped first paragraph, or whole reply in full mode) into sentence-sized
/// chunks for pipelined TTS synthesis: chunk 1 plays while chunk 2+ are still synthesizing.
///
/// Pure and deterministic with no `NaturalLanguage` dependency, so it builds and unit-tests under
/// Command Line Tools beside `SubmitTrigger` / `PocketText`. A wrong split only costs a tiny
/// extra synth call or a micro-gap — never wrong audio — so the boundary rules stay deliberately
/// simple: break on `.` / `!` / `?` followed by whitespace or end-of-text, and on newlines,
/// skipping decimals / version numbers (digit·digit), a small set of abbreviations, initials in
/// mid-sentence ("the U.S. builds") and the number of a list item, which stays with its item.
/// Fragments shorter than `minChunkChars` are folded into a neighbor so short replies don't
/// over-fragment.
public enum SentenceSplitter {

    /// Trimmed chunks shorter than this are merged into an adjacent chunk.
    private static let minChunkChars = 5

    /// Lowercased trailing tokens (letters + dots) that must not end a sentence.
    private static let abbreviations: Set<String> = [
        "e.g.", "i.e.", "etc.", "vs.", "dr.", "mr.", "mrs.", "ms.",
        "jr.", "sr.", "st.", "fig.", "no.", "vol.", "approx.",
    ]

    /// Break `text` into sentence chunks. Returns `[]` for blank input.
    public static func split(_ text: String) -> [String] {
        let chars = Array(text)
        var chunks: [String] = []
        var buffer: [Character] = []

        func flush() {
            let s = String(buffer).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { chunks.append(s) }
            buffer.removeAll(keepingCapacity: true)
        }

        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\n" {
                flush()
                i += 1
                continue
            }
            buffer.append(c)
            if c == "." || c == "!" || c == "?" {
                let atEnd = i + 1 >= chars.count
                let nextIsBoundary = atEnd || chars[i + 1].isWhitespace
                if nextIsBoundary, !isDecimalDot(chars, i), !endsWithAbbreviation(buffer),
                   !endsWithListNumber(buffer), !endsWithInitials(buffer, before: chars[(i + 1)...]) {
                    flush()
                }
            }
            i += 1
        }
        flush()

        return merged(chunks)
    }

    /// True when the `.` at `idx` sits between two digits (decimal or version number).
    private static func isDecimalDot(_ chars: [Character], _ idx: Int) -> Bool {
        guard chars[idx] == "." else { return false }
        let prev = idx - 1 >= 0 ? chars[idx - 1] : " "
        let next = idx + 1 < chars.count ? chars[idx + 1] : " "
        return prev.isNumber && next.isNumber
    }

    /// True when `buffer` (ending at the candidate punctuation) ends with a known abbreviation —
    /// e.g. the final dot of "e.g." or "Dr.".
    private static func endsWithAbbreviation(_ buffer: [Character]) -> Bool {
        abbreviations.contains(lastToken(buffer).lowercased())
    }

    /// The letters and dots `buffer` ends with.
    private static func lastToken(_ buffer: [Character]) -> String {
        String(buffer.reversed().prefix { $0.isLetter || $0 == "." }.reversed())
    }

    /// True for "2." where a list item starts: at the start of a line or a sentence, after a colon,
    /// comma or semicolon, or after an item "1.". "It took 5." ends a sentence.
    private static func endsWithListNumber(_ buffer: [Character]) -> Bool {
        let digits = buffer.dropLast().reversed().prefix { $0.isNumber }.count
        guard buffer.last == ".", (1...3).contains(digits) else { return false }
        let before = buffer.dropLast(digits + 1)
        guard let mark = before.last(where: { !$0.isWhitespace }) else { return true }
        guard before.last?.isWhitespace == true else { return false }
        let number = Int(String(buffer.dropLast().suffix(digits))) ?? 0
        return ":,;".contains(mark) || (" " + String(before)).contains(" \(number - 1). ")
    }

    /// True for a chunk that is only a list number: "2.".
    private static func isListNumber(_ chunk: String) -> Bool {
        !chunk.contains(" ") && endsWithListNumber(Array(chunk))
    }

    /// True for initials ("U.S.", "p.m.") when the sentence goes on: the next word is lowercase.
    private static func endsWithInitials(_ buffer: [Character], before rest: ArraySlice<Character>) -> Bool {
        guard rest.first(where: { !$0.isWhitespace })?.isLowercase == true else { return false }
        let parts = lastToken(buffer).split(separator: ".", omittingEmptySubsequences: false)
        return parts.count > 2 && parts.last == "" && parts.dropLast().allSatisfy { $0.count == 1 }
    }

    /// Fold chunks shorter than `minChunkChars` into a neighbor: previous, or the next when the
    /// short chunk leads or is a list number on a line of its own.
    private static func merged(_ chunks: [String]) -> [String] {
        guard chunks.count > 1 else { return chunks }
        var out: [String] = []
        for (index, chunk) in chunks.enumerated() {
            let numbersNext = isListNumber(chunk) && index + 1 < chunks.count
            if let last = out.last, isListNumber(last) || (chunk.count < minChunkChars && !numbersNext) {
                out[out.count - 1] = last + " " + chunk
            } else {
                out.append(chunk)
            }
        }
        if out.count > 1, out[0].count < minChunkChars {
            out[1] = out[0] + " " + out[1]
            out.removeFirst()
        }
        return out
    }
}
