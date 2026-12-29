import Foundation
import OpenWhispererKit

/// Checks for `SpeakerName`: what is left of a name another program sends, before it is drawn in
/// the overlay beside the app's own words.
func speakerNameFailures() -> [String] {
    var failures: [String] = []
    let table: [(raw: String?, name: String?, why: String)] = [
        // A name stays as it was sent.
        ("atlas", "atlas", "a plain name"),
        ("Product owner", "Product owner", "a space inside"),
        ("api/v2", "api/v2", "the signs of ASCII stay"),
        ("C++", "C++", "the signs of ASCII stay"),
        ("#3 (a_b) <x> *y* [z](w) ~ 50% & \"q\" 'r' `s` | \\ ^ $ @ ! ? ; , . = { } -",
         "#3 (a_b) <x> *y* [z](w) ~ 50% &…", "every sign but the colon, and nothing read as Markdown"),
        ("7", "7", "a number is a name"),
        ("Ζωή Søren 日本 한국 שרה سارة", "Ζωή Søren 日本 한국 שרה سارة", "letters of any script"),
        ("٣ ३", "٣ ३", "digits of any script"),

        // No name.
        (nil, nil, "not sent, or not a string"),
        ("", nil, "empty"),
        (" \n\t ", nil, "only spaces"),
        ("--- /", nil, "only signs"),
        ("🚨🤖", nil, "only emoji"),
        ("\u{3164}\u{115F}\u{FFA0}", nil, "Hangul fillers are letters nobody sees"),
        ("\u{200B}\u{FEFF}\u{2060}\u{AD}", nil, "only invisible characters"),
        ("\u{0301}\u{0301}", nil, "only accents"),
        ("²½", nil, "raised digits and fractions are no digits"),

        // All else is a space, and several are one.
        ("  atlas \t two  ", "atlas two", "spaces are trimmed and joined"),
        ("atlas\nNot typed", "atlas Not typed", "a line break is a space"),
        ("atlas\r\n\u{2028}\u{85}two", "atlas two", "every kind of line break"),
        ("Not typed: x", "Not typed x", "no colon"),
        ("a：b", "a b", "nor its wide form"),
        ("\u{A4E1}\u{A4F2}\u{A4FD}", "\u{A4E1}\u{A4F2}\u{A4FD}", "a tone letter of Lisu looks like one, and stays"),
        ("⚠️ release 🚀 notes", "release notes", "no warning sign, no emoji"),
        ("👩‍💻 atlas", "atlas", "an emoji made of several is one space"),
        ("1️⃣ atlas", "1 atlas", "a digit made into a picture is a digit"),
        ("ℹ️ atlas", "atlas", "the information sign counts as a letter, and is a picture"),
        ("a—b…c•d", "a b c d", "signs beyond ASCII"),
        ("a\u{A0}\u{3000}b", "a b", "wide and no-break spaces"),
        ("at\u{0}la\u{1B}s", "at la s", "control characters"),
        ("a\u{E000}b", "a b", "private characters, which have no picture"),

        // What nobody sees is removed, and leaves no gap.
        ("at\u{200B}la\u{AD}s", "atlas", "zero-width space, soft hyphen"),
        ("\u{202E}salta\u{202C}", "salta", "the order of the letters can't be turned round"),
        ("\u{2066}atlas\u{2069}\u{200F}\u{200E}", "atlas", "direction marks"),
        ("at\u{3164}las", "atlas", "a filler inside"),
        ("at\u{E0041}las\u{FE0F}", "atlas", "tags and variation selectors"),

        // Accents: two on a letter at most, none on its own.
        ("Ame\u{301}lie", "Ame\u{301}lie", "an accent stays"),
        ("a\u{302}\u{301}b", "a\u{302}\u{301}b", "two stay"),
        ("a\u{302}\u{301}\u{300}\u{303}b\u{304}", "a\u{302}\u{301}b\u{304}", "the third and later go, the next letter has its own"),
        ("a\u{302}\u{200D}\u{301}\u{200D}\u{300}", "a\u{302}\u{301}", "also with something invisible between them"),
        ("\u{301}\u{301}atlas \u{301}two", "atlas two", "one with no letter under it goes"),
        ("🚨\u{301}atlas", "atlas", "nor is an emoji a letter to sit on"),
        ("ก\u{E34}\u{E48}", "ก\u{E34}\u{E48}", "a Thai vowel and tone"),

        // 32 characters at most.
        (String(repeating: "a", count: 32), String(repeating: "a", count: 32), "32 fit"),
        (String(repeating: "a", count: 33), String(repeating: "a", count: 31) + "…", "33 do not"),
        ("release-notes-for-the-next-version", "release-notes-for-the-next-vers…", "the last of 32 says that there was more"),
        (String(repeating: "a", count: 30) + " bcd", String(repeating: "a", count: 30) + "…", "no space before the dots"),
        (String(repeating: "e\u{301}", count: 40), String(repeating: "e\u{301}", count: 31) + "…", "a letter with its accent is one character"),
        ("  " + String(repeating: "a", count: 32) + " \n", String(repeating: "a", count: 32), "counted after the spaces are gone"),

        // 96 code points at most, three for each character: some letters join without end into one.
        (String(repeating: "\u{1100}", count: 256), String(repeating: "\u{1100}", count: 95) + "…", "a Korean consonant that never ends is one character"),
        (String(repeating: "\u{915}\u{94D}", count: 128), String(repeating: "\u{915}\u{94D}", count: 47) + "\u{915}…", "nor do joined Hindi letters end"),
        ("atlas " + String(repeating: "\u{1100}", count: 91), "atlas " + String(repeating: "\u{1100}", count: 89) + "…", "97 do not fit"),
        ("atlas " + String(repeating: "\u{1100}", count: 90), "atlas " + String(repeating: "\u{1100}", count: 90), "96 do"),
        (String(repeating: "\u{1112}\u{1161}\u{11AB}", count: 32), String(repeating: "\u{1112}\u{1161}\u{11AB}", count: 32),
         "32 Korean syllables fit, each written as three letters"),
        (String(repeating: "\u{1112}\u{1161}\u{11AB}", count: 33), String(repeating: "\u{1112}\u{1161}\u{11AB}", count: 31) + "…", "33 do not"),
        (String(repeating: "e\u{302}\u{301}", count: 32), String(repeating: "e\u{302}\u{301}", count: 32), "nor do two accents on each letter cost one"),

        // The first 256 code points only.
        (String(repeating: "\u{200B}", count: 255) + "ab", "a", "nothing after the 256th is read"),
        (String(repeating: "\u{200B}", count: 256) + "ab", nil, "also when nothing before it is left"),
        (String(repeating: "a", count: 2_000_000), String(repeating: "a", count: 31) + "…", "however long it is"),
    ]
    for (raw, name, why) in table {
        let got = SpeakerName.cleaned(raw)
        // By code points: Swift finds two spellings of one accent equal.
        if got.map({ Array($0.unicodeScalars) }) != name.map({ Array($0.unicodeScalars) }) {
            func shown(_ s: String?) -> String { s.map { $0.prefix(60).debugDescription } ?? "nil" }
            failures.append("SpeakerName: \(why): \(shown(raw)) gave \(shown(got)), expected \(shown(name))")
        }
        // Whatever comes in, a cleaned name is one line of 32 characters, 96 code points at most, and is not cleaned further
        // but for the dots, which stand for the rest.
        if let got {
            if got.count > SpeakerName.maxLength || got.unicodeScalars.count > 96 || got.contains(where: { $0.isNewline || $0 == ":" }) || got.hasPrefix(" ") || got.hasSuffix(" ") {
                failures.append("SpeakerName: \(why): \(got.debugDescription) is not one line of 32 characters and 96 code points with no colon")
            }
            if !got.hasSuffix("…"), SpeakerName.cleaned(got) != got {
                failures.append("SpeakerName: \(why): \(got.debugDescription) changes when it is cleaned again")
            }
        }
    }
    if SpeakerName.maxLength != 32 { failures.append("SpeakerName.maxLength is \(SpeakerName.maxLength); 32 is what callers are told") }
    return failures
}
