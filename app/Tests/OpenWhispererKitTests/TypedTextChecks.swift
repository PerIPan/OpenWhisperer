import OpenWhispererKit

/// Checks for `TypedText`: what is typed by key events, and in which pieces.
func typedTextFailures() -> [String] {
    var failures: [String] = []

    let family = "👨‍👩‍👧‍👦👩🏽‍🚀"          // two Characters, the first of 11 UTF-16 units
    let longest = "e" + String(repeating: "\u{0301}", count: 20)   // one Character of 21 units
    for (name, text) in [
        ("empty", ""),
        ("short", "Fix the bug."),
        ("16 units", "0123456789abcdef"),
        ("17 units", "0123456789abcdefg"),
        ("emoji on the cut", "0123456789abcde😀 and on"),
        ("rare CJK on the cut", "今日は駅前でみんなと一緒に𠮷野家へ行きました"),
        ("emoji sequences", "see " + family + family + " there"),
        ("one Character over the limit", "ab" + longest + "cd"),
        ("newlines", "one\ntwo\r\nthree"),
    ] {
        let chunks = TypedText.chunks(text)
        if chunks.flatMap({ $0 }) != Array(text.utf16) {
            failures.append("TypedText.chunks(\(name)): the pieces do not add up to the text")
        }
        for chunk in chunks {
            let piece = String(decoding: chunk, as: UTF16.self)
            if Array(piece.utf16) != chunk { failures.append("TypedText.chunks(\(name)): \(piece.debugDescription) holds half a character") }
            if chunk.count > TypedText.chunkLimit, piece.count > 1 {
                failures.append("TypedText.chunks(\(name)): \(chunk.count) units in one key event")
            }
            if chunk.isEmpty { failures.append("TypedText.chunks(\(name)): an empty piece") }
        }
    }
    let full = TypedText.chunks("0123456789abcdefg").map(\.count)
    if full != [16, 1] { failures.append("TypedText.chunks: 17 letters went in pieces of \(full), not [16, 1]") }

    for (text, expected) in [
        ("plain text, and ünïcödé 👨‍👩‍👧‍👦", "plain text, and ünïcödé 👨‍👩‍👧‍👦"),
        ("two\nlines\tand a tab", "two\nlines\tand a tab"),
        ("escape \u{1B}[31m, Ctrl+C \u{03}, delete \u{7F}", "escape [31m, Ctrl+C , delete "),
        ("C1 \u{9B}2J", "C1 2J"),
        ("one\r\ntwo", "one\ntwo"),
        ("\u{00}\u{07}", ""),
        // French spacing. A terminal takes the first for Option+Space, not for a space.
        ("Pr\u{EA}t\u{A0}?\u{202F}Oui\u{202F}!", "Pr\u{EA}t ? Oui !"),
        ("thin\u{2009}and ideographic\u{3000}stay", "thin\u{2009}and ideographic\u{3000}stay"),
    ] where TypedText.clean(text) != expected {
        failures.append("TypedText.clean(\(text.debugDescription)) -> \(TypedText.clean(text).debugDescription)")
    }
    return failures
}
