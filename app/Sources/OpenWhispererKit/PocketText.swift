import Foundation

/// The text Pocket TTS is handed: what it reads right is left alone, what it measurably misreads is
/// rewritten. Deliberately **not** a general number normalizer — Kokoro's `NumberNormalizer` (deleted
/// with Kokoro, 3 Nov 2026) would have done harm here: "2.0.8" became "two point zero.eight", which
/// Pocket reads correctly as written.
///
/// Every rule here comes from a measurement (2026-10-29, Heart on the 100M model, read back through
/// WhisperKit turbo). Read **right** as written, so untouched: API, PR, CI, MCP, HTTP, TTS, ID, AI,
/// UI, UX, OS, IT, US, IO, ETA, CLI, SDK, GPU, CPU, DMG, TCC, OK, plurals (APIs, URLs), JSON, YAML,
/// README, GitHub, Xcode, macOS, iOS, "4.2", "340", "1,250", "12%", "2.0.8", and "7:30", "14:05",
/// "9:05 AM". Read **wrong**, so rewritten:
///
/// - `$5.99 a month` → heard "$5." — the rest of the sentence was **lost**. Now "5 dollars and 99 cents".
/// - `2:00 PM` → heard "2,000 p.m.". An on-the-hour time drops its ":00".
/// - `10-20` → heard "1020". A range of two numbers says "to".
/// - `WHO is it?` → heard "Oh is it?" (Estia found the same: "Though is it?"); "W-H-O" was right.
/// - `TODO` → heard "total"; "to-do" was right.
///
/// Measured on 24 Dec 2026, the same way:
///
/// - `$3.5 per million tokens` → heard "$3"; `$0.075 per request` → heard "$0." and the rest was
///   **lost**; `$1.2T` → heard "1.5%". The amount as written, then "dollars", was right.
/// - `Pass $1 and $2 to the script` → heard "Pass $1 to the script". "dollar 1" was right.
/// - `5 - 3 = 2` → heard "5 3, 2": neither sign is read. "5 minus 3 equals 2" was right.
/// - `5:00 minutes` → heard "5 Zowern minutes"; `2:00 hours` → heard "2,000 hours".
///
/// Then the pause guard (`paced`). Extend by measurement, not by guess: an all-caps word that reads
/// as an English word is the pattern to look for (WHO), not acronyms in general — Pocket reads those.
public enum PocketText {
    public static func spoken(_ text: String) -> String {
        paced(rewrite(oneLine(text)))
    }

    /// The text for a line in `language`. English gets the measured rewrites above; the six other
    /// languages get only one line and the pause guard — the rewrites write English words
    /// ("dollars", "o'clock"), and nothing has been measured in those languages yet. Each language's
    /// own config already maps the characters its model never saw (quotes, brackets, `¿`).
    public static func spoken(_ text: String, language: String) -> String {
        language == PocketTTS.english.language ? spoken(text) : paced(oneLine(text))
    }

    /// Whether `text` holds a letter or a digit. Of a line without one ("-----", "|---|---|", a lone
    /// emoji) the program makes a noise of about a second (measured, 24 Dec 2026), so it is not
    /// spoken. U+FE0F makes an emoji of a letter or a digit: 1️⃣, ℹ️.
    public static func hasWords(_ text: String) -> Bool {
        text.contains { ($0.isLetter || $0.isNumber) && !$0.unicodeScalars.contains("\u{FE0F}") }
    }

    /// Smart apostrophes plain (the config also maps them; doing it here keeps the rules below
    /// simple) and one line — a newline is a paragraph to us but nothing to the program.
    static func oneLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func rewrite(_ text: String) -> String {
        var s = text
        // Ranges of times and of money first: the rules below would otherwise rewrite each side
        // and leave a hyphen between them ("9 o'clock-17 hundred", "10 dollars-20").
        s = replace(s, #"(?<![0-9:.])([0-9]{1,2}:[0-9]{2})\s?[-–]\s?([0-9]{1,2}:[0-9]{2})(?![0-9:])"#) { g in
            "\(g[1] ?? "") to \(g[2] ?? "")"
        }
        s = replace(s, #"\$"# + amount + scale + #"?\s?[-–]\s?\$?"# + amount + scale + #"?"# + amountEnd) { g in
            let low = g[1] ?? "", high = g[3] ?? ""
            // Pocket reads "3.50 to 4.50 dollars" as 350 and 450, so cents are said on each side.
            if g[2] == nil, g[4] == nil, hasCents(low) || hasCents(high) {
                return "\(dollars(low)) to \(dollars(high))"
            }
            return "\(scaled(low, g[2])) to \(scaled(high, g[4])) dollars"
        }
        // `$1` in a line about a script is its first argument, not a price.
        if namesArguments(s) {
            s = replace(s, #"\$([0-9])(?!"# + scale + ")" + amountEnd) { g in "dollar \(g[1] ?? "")" }
        }
        // Money. Digits stay digits (Pocket reads them), only the shape changes. Thousands groups
        // are matched exactly and the amount must end there, so a comma or full stop after it
        // ("$20, billed") stays prose.
        s = replace(s, #"\$"# + amount + scale + #"?"# + amountEnd) { g in
            g[2] == nil ? dollars(g[1] ?? "") : "\(scaled(g[1] ?? "", g[2])) dollars"
        }
        // A length of time, not a time of day. "14:00 hours" is one, and is left to the next rule.
        s = replace(s, #"(?<![0-9:.])([0-9]{1,2}):00(?=[\s-]?(?:minutes?|mins?|seconds?|secs?)\b)"#) { g in g[1] ?? "" }
        s = replace(s, #"(?<![0-9:.])([1-9]|1[0-2]):00(?=[\s-]?(?:hours?|hrs?)\b)"#) { g in g[1] ?? "" }
        // On-the-hour times. With am/pm the hour alone ("2 PM"); without, a 12-hour hour says
        // o'clock and a 24-hour one hundred ("14 hundred"), the way people say them.
        s = replace(s, #"(?<![0-9:.])([0-9]{1,2}):00(?![0-9:])(\s*(?:[AaPp]\.?\s?[Mm]\.?))?"#) { g in
            let hour = g[1] ?? ""
            if let suffix = g[2] { return hour + suffix }
            let h = Int(hour) ?? 0
            return h >= 13 || hour.hasPrefix("0") ? "\(hour) hundred" : "\(hour) o'clock"
        }
        // A subtraction, known by its result; any other pair of numbers is a range.
        s = replace(s, #"(?<![\p{L}0-9:/\-]|[0-9]\.)([0-9]{1,4})\s?[-–]\s?([0-9]{1,4})\s?(=|is|equals|leaves|gives|makes)\s?(-?[0-9]{1,4})(?![\p{L}0-9]|[.,:][0-9])"#) { g in
            guard let a = Int(g[1] ?? ""), let b = Int(g[2] ?? ""), Int(g[4] ?? "") == a - b else { return g[0] ?? "" }
            let sign = g[3] ?? ""
            return "\(a) minus \(b) \(sign == "=" ? "equals" : sign) \(a < b ? "minus " : "")\(abs(a - b))"
        }
        // A range of exactly two numbers — including at a sentence's end or before a colon, where
        // most of them are: a full stop or colon only blocks it when a digit follows (a version, a
        // time). Dates (2026-10-29), versions (3.10-3.12), sequences (1-2-3) and names with digits
        // (x86-64, COVID-19) stay out; so do a year-month (2026-10) and a phone number (555-1234).
        s = replace(s, #"(?<![\p{L}0-9:/\-]|[0-9]\.)([0-9]{1,4})\s?[-–]\s?([0-9]{1,4})(?![\p{L}0-9/\-]|[.:][0-9])"#) { g in
            let a = g[1] ?? "", b = g[2] ?? ""
            if a.count == 4, b.count == 2, let month = Int(b), (1...12).contains(month) { return g[0] ?? "" }
            if a.count == 3, b.count == 4 { return g[0] ?? "" }
            return "\(a) to \(b)"
        }
        // All-caps words Pocket reads as a different English word.
        s = replace(s, #"(?<![\p{L}\p{N}])WHO(?![\p{L}\p{N}])"#) { _ in "W-H-O" }
        s = replace(s, #"(?<![\p{L}\p{N}])TODO(s?)(?![\p{L}\p{N}])"#) { g in "to-do" + (g[1] ?? "") }
        return s
    }

    // MARK: - Money

    /// "5", "1,250", "3.5", "0.075".
    private static let amount = #"([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]+)?|[0-9]+(?:\.[0-9]+)?)"#
    /// "k", "M", "B", "T" (not the T of "T-shirts"), or the word.
    private static let scale = #"(?:[\s\-]?([kKmMbBT](?!-\p{L})|(?i:thousand|million|billion|trillion))(?![\p{L}0-9]))"#
    private static let amountEnd = #"(?![0-9]|[.,][0-9]|\p{L})"#

    private static func hasCents(_ amount: String) -> Bool {
        amount.range(of: #"\.[0-9]{2}$"#, options: .regularExpression) != nil
    }

    /// "5 dollars and 99 cents", "1 dollar", "3.5 dollars".
    private static func dollars(_ amount: String) -> String {
        guard hasCents(amount) || !amount.contains(".") else { return "\(scaled(amount, nil)) dollars" }
        let parts = amount.split(separator: ".").map(String.init)
        let units = Int(parts[0].replacingOccurrences(of: ",", with: "")) ?? 0
        var out = "\(parts[0]) dollar" + (units == 1 ? "" : "s")
        if parts.count > 1, let cents = Int(parts[1]), cents > 0 {
            out += " and \(cents) cent" + (cents == 1 ? "" : "s")
        }
        return out
    }

    /// "1.5 million", "3.5": the scale as a word, and no zeros at the end of a decimal.
    private static func scaled(_ amount: String, _ scale: String?) -> String {
        let number = amount.contains(".")
            ? amount.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) : amount
        guard let scale = scale?.lowercased() else { return number }
        let word = ["k": "thousand", "m": "million", "b": "billion", "t": "trillion"][scale] ?? scale
        return "\(number) \(word)"
    }

    /// Whether the line is about a script's arguments and not about money: it names one, has no
    /// word for a price, no amount an argument can't be ("$40", "$3.50"), and words next to an
    /// amount that go with an argument. A word about scripts alone is not enough: "The script
    /// saved you $5 today" is money. When in doubt it is money.
    private static func namesArguments(_ s: String) -> Bool {
        func has(_ words: String) -> Bool {
            s.range(of: #"\b(?:"# + words + ")", options: [.regularExpression, .caseInsensitive]) != nil
        }
        // "awk", "pass $1", "argument $1", "reads the path from $1"; not "takes $5 of credits" or
        // "takes the rate from $5 to $7".
        let before = #"awk\b|positional\b"#
            + #"|(?:pass(?:es|ed|ing)?|takes?|reads?|expects?|accepts?|args?|arguments?|parameters?|variables?)\s+\$[0-9](?!\s+(?:of|off|from|in|to\s+run)\b)"#
            + #"|(?:pass(?:es|ed|ing)?|takes?|reads?|gets?|expects?|accepts?)(?:\s+[\w\-]+){1,4}\s+(?:as|from|in)\s+\$[0-9](?!\s+to\s+\$)"#
        // "$1 as the name", "$1 is empty", "$1 and $2 to the script".
        let after = #"\$[0-9]\s+(?:as\s+(?:the|its|an?)|is\s+(?:the|its|empty|missing|unset|not\s+set)|to\s+the\s+(?:script|function|command))\b"#
        return has(#"script|shell\b|bash\b|zsh\b|awk\b|args?\b|argument|parameter|positional|variable|regex"#)
            && s.range(of: #"\$[0-9][0-9.,]*[0-9]"#, options: .regularExpression) == nil
            && !has(#"cost|pric|pay|paid\b|per\b|month|year|dollar|cheap|bill|fee|budget|spen[dt]|worth|charg|buy|bought|sell|sold|credit|refund|amount"#)
            && (has(before) || s.range(of: after, options: [.regularExpression, .caseInsensitive]) != nil)
    }

    // MARK: - Pause guard

    /// The longest stretch left without a pause mark, in characters. A long run of words with no
    /// comma can make the model "run away" — the clip goes on to the program's time budget with
    /// its end garbled, and the run still exits cleanly, so nothing reports it (Estia, 25 Oct, on
    /// the 18M model, from ~400 characters). The 100M model Heart runs on read an 85-word,
    /// 489-character stretch word for word here (2026-10-29), so this is a margin, not a measured
    /// edge: well under where the small model failed, well over any sentence a summary contains.
    public static let paceLimit = 300

    /// Words a break sounds natural before.
    static let breakWords: Set<String> = [
        "and", "but", "or", "so", "then", "because", "which", "while", "when", "where", "although",
        "though", "unless", "until", "after", "before", "since",
    ]

    /// `text` with a comma inserted into any stretch longer than `paceLimit`, before a conjunction
    /// near the stretch's middle when there is one, else at the nearest word break. Unchanged when
    /// no stretch is that long — every ordinary sentence comes back byte for byte.
    public static func paced(_ text: String) -> String {
        var out = ""
        var stretch = ""
        for ch in text {
            stretch.append(ch)
            if ",;:.!?…—–()".contains(ch) {
                out += split(stretch)
                stretch = ""
            }
        }
        return out + split(stretch)
    }

    /// One stretch (ending at a pause mark or the text's end), cut until every piece fits.
    static func split(_ stretch: String) -> String {
        guard stretch.count > paceLimit else { return stretch }
        let chars = Array(stretch)
        let middle = chars.count / 2
        // Candidate breaks: the index of each space; prefer one before a break word.
        var best: Int?
        var bestCost = Int.max
        for i in chars.indices where chars[i] == " " && i > 0 && i < chars.count - 1 {
            let next = String(chars[(i + 1)...].prefix { $0.isLetter }).lowercased()
            let cost = abs(i - middle) + (breakWords.contains(next) ? 0 : paceLimit / 4)
            if cost < bestCost { bestCost = cost; best = i }
        }
        guard let cut = best else { return stretch }  // one enormous word: nothing to do
        let head = String(chars[..<cut])
        let tail = String(chars[cut...])
        return split(head + ",") + split(tail)
    }

    // MARK: -

    /// Regex replace with the replacement computed from capture groups (`g[0]` the whole match,
    /// nil for a group that took no part). Foundation-only so it builds under Command Line Tools.
    static func replace(_ s: String, _ pattern: String, _ transform: ([String?]) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let groups: [String?] = (0..<m.numberOfRanges).map {
                let r = m.range(at: $0)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
            out += transform(groups)
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }
}
