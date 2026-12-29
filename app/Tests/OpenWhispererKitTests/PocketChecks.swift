import Foundation
import OpenWhispererKit

/// Checks for the Pocket TTS layer: the voice table and pins, the text pass (every rule a measured
/// misreading), the WAV handling, the run's argv/env/sandbox, and the rest policy.
func pocketFailures() -> [String] {
    var failures: [String] = []
    func check(_ ok: Bool, _ what: String) { if !ok { failures.append("Pocket: \(what)") } }

    // MARK: voice table

    check(PocketTTS.defaultVoiceID == "pocket:heart", "default voice is pocket:heart (owner, 2026-10-29)")
    check(PocketTTS.voices.map(\.name) == ["heart", "jane", "eve", "vera", "alba", "michael"], "voice order")
    check(Set(PocketTTS.voices.map(\.name)).count == PocketTTS.voices.count, "voice names unique")
    check(PocketTTS.voices.filter(\.bundled).map(\.name) == ["heart"], "only Heart ships with the app")
    for v in PocketTTS.voices {
        check(v.file.sha256.count == 64 && v.file.sha256.allSatisfy(\.isHexDigit), "\(v.name): sha256 is 64 hex")
        check(v.bundled == (v.file.url == nil), "\(v.name): bundled ⇔ no download URL")
        check(v.file.bytes > 1_000_000, "\(v.name): size plausible")
        if let url = v.file.url {
            check(url.host == "huggingface.co" && url.path.contains("/kyutai/pocket-tts-without-voice-cloning/resolve/"),
                  "\(v.name): downloads from the non-gated repo, at a commit")
            check(url.path.contains("/languages/english/embeddings/\(v.name).safetensors"), "\(v.name): 100M English embeddings path")
        }
        check(v.id == "pocket:\(v.name)", "\(v.name): id shape")
    }
    check(PocketTTS.voice(named: "heart")?.gainDB == 1.0, "Heart's measured gain")
    check(PocketTTS.voices.filter { $0.gender == "Male" }.map(\.name) == ["alba", "michael"], "alba & michael for males (owner)")
    check(PocketTTS.voices.allSatisfy { $0.model == PocketTTS.english && $0.language == "en" && !$0.followsText },
          "the six English voices speak the English model and never follow the text")
    check(PocketTTS.voice(named: "alba")?.personaKey == nil, "Alba: accent undocumented → no persona")
    check(PocketTTS.voice(named: "vera")?.personaKey == "b", "Vera: VCTK p229, Southern England → British")
    for n in ["heart", "jane", "eve", "michael"] { check(PocketTTS.voice(named: n)?.personaKey == "a", "\(n): American") }
    check(PocketTTS.voice(forID: "pocket:heart")?.name == "heart", "forID")
    check(PocketTTS.voice(forID: " POCKET:Jane ")?.name == "jane", "forID: case + whitespace")
    check(PocketTTS.voice(forID: "pocket:nobody") == nil, "forID: unknown name")
    check(PocketTTS.voice(forID: "af_heart") == nil, "forID: Kokoro id")
    check(PocketTTS.isPocketID("pocket:nobody") && !PocketTTS.isPocketID("af_heart"), "isPocketID")
    for f in [PocketTTS.english.weights, PocketTTS.english.tokenizer] {
        check(f.url?.path.contains("/languages/english/") == true, "\(f.name): 100M English model path")
    }
    check(PocketTTS.english.weights.bytes == 219_029_196, "weights size (verified download 2026-10-29)")
    // English's files stay where 2.0.9 put them, so an installed model is never fetched again.
    check(PocketTTS.english.weights.name == "model.safetensors" && PocketTTS.english.tokenizer.name == "tokenizer.json"
          && PocketTTS.english.configName == "english.yaml" && PocketTTS.voice(named: "jane")?.file.name == "voices/jane.safetensors",
          "English file names unchanged since 2.0.9")

    // MARK: the six other languages (owner, 3 Nov 2026: Pocket TTS is the only engine; Estia's
    // jane in each, pins from local-assistant 71019c6d, sizes and hashes re-verified 3 Nov)

    check(PocketTTS.languages == ["en", "es", "it", "pt", "nl", "de", "fr"], "Pocket speaks English plus six languages")
    check(PocketTTS.languageModels.map(\.name) == ["spanish", "italian", "portuguese", "dutch", "german", "french"],
          "the six models, by the release's names")
    check(PocketTTS.languageModels.map(\.language) == ["es", "it", "pt", "nl", "de", "fr"], "the six models' codes")
    check(PocketTTS.models.first == PocketTTS.english && PocketTTS.models.count == 7, "models: English first, then the six")
    let pins: [String: (weights: String, tokenizer: String, tokenizerBytes: Int, jane: String, gain: Double)] = [
        "spanish": ("c4988ff376692f2ab1e85b17350755b08f16e49c0b5f0de8b271efa9abd71de7",
                    "9ade09bbdc64ab2b59952b90773fa0890b780ece4fd5aef0d36a00c6ad5f0531", 246_610,
                    "a1f1c36c155e84da0bce58d635128059413e618324d47f9679aa012d8bdeb9a0", -1.0),
        "italian": ("16365c43eaabee9b222cd414d6a48f0976b4800a21fe5d55253f645eff7eeb1f",
                    "4bc1c0d4d54f9480183e94c94cfabf74fd89b0912537d4ef607d1982c4a381ec", 246_586,
                    "b9787a3a8e3d3e608c493bd24ec2880fe65717807f938a8c1565c126590acdc4", -3.5),
        "portuguese": ("28e20f32515ba8bd0eaec69671f11f8921414fcdc375aa072fa09f46cc1057c5",
                       "b33e269f7f042a763080d71ba087d74d2f6759674b238a723c028e436b1a25ab", 247_014,
                       "161d4cc6b023d20207220d3687e42d41847c1f823956062646b0c9e22705805e", -1.0),
        "dutch": ("59b5c3249ab05e8b5fcb0a296e9b0cb0c0a20da5e1fd28c04bb90b2175612aeb",
                  "e6f610b98c427641b4ab0e1024dca7843e3d6b620871a14b204932e42c5a1736", 245_206,
                  "36816d4767fe69a67eeb4d9778c71eea272f34d99d63c2af8c47cf772339b5c1", -4.5),
        "german": ("9fe42605604832349e3f495177bde56b77ae8fee73b2ed4b63236092ccde7621",
                   "2d77849811e3d1b6ae80e5b11b203f57e1847901104d8a0573b34f46f8dddb53", 245_966,
                   "bd1bc91fd38a724b14f5c9cb4d67327f968568beb28d72fe7bb81f0fba75b685", -4.5),
        "french": ("56366cfed6c25bfcd3bf4c61e66e06efaf52e78a5d06e1dcade1c588495bc699",
                   "6211acffe9cb95172f71f0051f18e26ea305b2b32ea00b331ee976551c70887f", 246_403,
                   "1482685d8a1a22a7294df650f61293bab353445710e26a60ae057cbf4ad85221", -3.5),
    ]
    let weightsRevision = "1e08e6a23401048648a9fdcfde2f89348215c2a7"
    for model in PocketTTS.languageModels {
        guard let pin = pins[model.name] else { failures.append("Pocket: no expected pins for \(model.name)"); continue }
        check(model.weights.sha256 == pin.weights && model.weights.bytes == 219_029_196, "\(model.name): weights pin")
        check(model.weights.name == "\(model.name)/model.safetensors", "\(model.name): weights in its own folder")
        check(model.weights.url?.path == "/kyutai/pocket-tts-without-voice-cloning/resolve/\(weightsRevision)/languages/\(model.name)/model.safetensors",
              "\(model.name): weights from the non-gated repo at the release's revision")
        check(model.tokenizer.sha256 == pin.tokenizer && model.tokenizer.bytes == pin.tokenizerBytes, "\(model.name): tokenizer pin")
        check(model.tokenizer.name == "\(model.name)/tokenizer.json", "\(model.name): tokenizer in its own folder")
        let tokenizerRevision = model.name == "french" ? "8843db76457a91db32077edf8dfcd1c0e3e755fd" : "4e1e0a3e611c51c0b4ed8174fc10f32a54644303"
        check(model.tokenizer.url?.path == "/kyutai/pocket-tts-without-voice-cloning/resolve/\(tokenizerRevision)/languages/\(model.name)/tokenizer.json",
              "\(model.name): tokenizer at the revision the program names")
        check(model.configName == "\(model.name).yaml", "\(model.name): config name")
        let config = model.configText(weights: "/P/\(model.name)/model.safetensors", tokenizer: "/P/\(model.name)/tokenizer.json")
        check(config.hasPrefix("weights_path: '/P/\(model.name)/model.safetensors'"), "\(model.name): config names the checked weights")
        check(config.contains("tokenizer_path: '/P/\(model.name)/tokenizer.json'"), "\(model.name): config names the checked tokenizer")
        check(config.contains("sample_rate: 24000") && config.contains("replace_characters:")
              && !config.contains("{weights}") && !config.contains("{tokenizer}") && !config.contains("hf://"),
              "\(model.name): config filled, local files only")
        guard let jane = PocketTTS.voice(named: "jane", language: model.language) else {
            failures.append("Pocket: no jane in \(model.name)"); continue
        }
        check(jane.model == model && jane.language == model.language && jane.followsText, "\(model.name): jane speaks its model and follows the text")
        check(jane.id == "pocket:\(model.language):jane", "\(model.name): jane's id")
        check(jane.file.sha256 == pin.jane && jane.file.bytes == 7_325_496 && !jane.bundled, "\(model.name): jane's pin")
        check(jane.file.name == "\(model.name)/voices/jane.safetensors", "\(model.name): jane in the model's folder")
        check(jane.file.url?.path == "/kyutai/pocket-tts-without-voice-cloning/resolve/\(weightsRevision)/languages/\(model.name)/embeddings/jane.safetensors",
              "\(model.name): jane at the weights' revision")
        check(jane.gainDB == pin.gain, "\(model.name): jane's measured gain (Estia)")
        check(jane.gender == "Female" && jane.personaKey == nil, "\(model.name): jane is female and carries no persona key")
    }
    check(PocketTTS.languageVoices.count == 6 && PocketTTS.languageVoices.allSatisfy { $0.name == PocketTTS.languageVoiceName },
          "one voice per language: jane (owner, Estia 25 Oct)")
    check(PocketTTS.allVoices.count == 12, "12 voices: six English, jane in six languages")
    check(PocketTTS.model(language: "de")?.name == "german" && PocketTTS.model(language: "en") == PocketTTS.english
          && PocketTTS.model(language: "pl") == nil && PocketTTS.model(language: "ja") == nil, "model(language:): Pocket's seven, nothing else")
    // German and French drop semicolons; French turns a colon into a comma (the release's own configs).
    let german = PocketTTS.model(language: "de")!.configText(weights: "/w", tokenizer: "/t")
    let french = PocketTTS.model(language: "fr")!.configText(weights: "/w", tokenizer: "/t")
    let spanish = PocketTTS.model(language: "es")!.configText(weights: "/w", tokenizer: "/t")
    check(german.contains("remove_semicolons: true") && french.contains("remove_semicolons: true")
          && !spanish.contains("remove_semicolons"), "config heads: semicolons")
    check(french.contains("':': ','") && spanish.contains("'¿': ''"), "config heads: language characters")
    // Ids: the language rides inside (pocket:<code>:<name>), English keeps its 2.0.9 shape.
    check(PocketTTS.voice(forID: "pocket:de:jane")?.language == "de", "forID: language voice")
    check(PocketTTS.voice(forID: " POCKET:DE:Jane ")?.id == "pocket:de:jane", "forID: language voice, case + whitespace")
    check(PocketTTS.voice(forID: "pocket:en:heart")?.id == "pocket:heart", "forID: an explicit en is English")
    check(PocketTTS.voice(forID: "pocket:pl:jane") == nil, "forID: no Polish model")
    check(PocketTTS.voice(forID: "pocket:de:heart") == nil, "forID: no German Heart")
    check(PocketTTS.voice(forID: "pocket:de") == nil && PocketTTS.voice(forID: "pocket:de:jane:x") == nil, "forID: malformed")
    check(PocketTTS.voice(named: "jane", language: "en")?.id == "pocket:jane", "named+language: English jane")

    // MARK: text pass — each rule is a measured misreading (see PocketText)

    func said(_ input: String, _ expected: String, _ why: String) {
        let got = PocketText.spoken(input)
        if got != expected { failures.append("PocketText [\(why)]: \(input.debugDescription) → \(got.debugDescription), expected \(expected.debugDescription)") }
    }
    // Left alone: Pocket reads these right as written (measured).
    for unchanged in ["The API returned an error.", "Open a PR and wait for CI to pass.", "Version 2.0.8 is out.",
                      "It took 4.2 seconds, and 340 tests passed.", "Coverage is up 12% this week.",
                      "We have 1,250 users.", "Remind me at 7:30.", "The build ran at 14:05.", "Call me at 9:05 AM.",
                      "Check the README first.", "Open GitHub in Xcode on macOS and iOS.", "Two APIs and three URLs changed."] {
        said(unchanged, unchanged, "already right")
    }
    said("It costs $5.99 a month.", "It costs 5 dollars and 99 cents a month.", "money: was cut to \"$5.\"")
    said("Only $1 left, then $2,500.", "Only 1 dollar left, then 2,500 dollars.", "money: singular, thousands")
    said("$3.00 flat.", "3 dollars flat.", "money: zero cents dropped")
    said("The meeting is at 2:00 PM.", "The meeting is at 2 PM.", "on the hour: was \"2,000 p.m.\"")
    said("Meet at 9:00 a.m. sharp.", "Meet at 9 a.m. sharp.", "on the hour, a.m.")
    said("It starts at 3:00.", "It starts at 3 o'clock.", "on the hour, 12-hour")
    said("Deploy at 14:00.", "Deploy at 14 hundred.", "on the hour, 24-hour")
    said("Pages 10-20 need review.", "Pages 10 to 20 need review.", "range: was \"1020\"")
    said("Released 2026-10-29.", "Released 2026-10-29.", "a date is not a range")
    said("Built for x86-64 and COVID-19 data.", "Built for x86-64 and COVID-19 data.", "names with digits are not ranges")
    // Review, 2026-10-29: a range at a sentence's end (where SentenceSplitter puts most of them)
    // or before a colon was missed; a comma after an amount was swallowed into it; k/M/B and
    // decimal amounts were mangled; year-months and phone numbers became ranges.
    said("I edited lines 10-20.", "I edited lines 10 to 20.", "range at sentence end")
    said("Ports 8000-8010.", "Ports 8000 to 8010.", "range at sentence end, 4 digits")
    said("See lines 10-20: they changed.", "See lines 10 to 20: they changed.", "range before a colon")
    said("It takes 2–3 days.", "It takes 2 to 3 days.", "en dash range")
    said("Python 3.10-3.12 works.", "Python 3.10-3.12 works.", "version range untouched")
    said("Steps 1-2-3 again.", "Steps 1-2-3 again.", "three-part sequence untouched")
    said("Shipped the 2026-10 build.", "Shipped the 2026-10 build.", "year-month is not a range")
    said("Call 555-1234 now.", "Call 555-1234 now.", "phone number is not a range")
    said("Open 9:00-17:00 daily.", "Open 9 o'clock to 17 hundred daily.", "time range")
    said("It costs $20, billed yearly.", "It costs 20 dollars, billed yearly.", "money: comma after amount")
    said("That is $1,000, give or take.", "That is 1,000 dollars, give or take.", "money: thousands then comma")
    said("Budgets: $5, $10 and $20.", "Budgets: 5 dollars, 10 dollars and 20 dollars.", "money: list")
    said("They raised $1.5M last year.", "They raised 1.5 million dollars last year.", "money: millions")
    said("About $2.5k a month.", "About 2.5 thousand dollars a month.", "money: thousands suffix")
    said("A $3B market.", "A 3 billion dollars market.", "money: billions")
    said("Plans are $10-20 a seat.", "Plans are 10 to 20 dollars a seat.", "money range")
    said("It was $1,000.50 exactly.", "It was 1,000 dollars and 50 cents exactly.", "money: thousands and cents")
    // 24 Dec 2026, measured: what was heard is in the reason.
    said("It costs $3.5 per million tokens, down from $15.", "It costs 3.5 dollars per million tokens, down from 15 dollars.",
         "money, one decimal: was \"$3\"")
    said("It costs $0.075 per request.", "It costs 0.075 dollars per request.", "money, three decimals: was \"$0.\", the rest lost")
    said("It is $5.999.", "It is 5.999 dollars.", "money, three decimals at the end")
    said("The total was $1,250.5 last month.", "The total was 1,250.5 dollars last month.", "money: thousands and one decimal")
    said("We raised $20 million.", "We raised 20 million dollars.", "money, scale word: was \"20 dollars million\"")
    said("It sold for $1.25 Billion.", "It sold for 1.25 billion dollars.", "money, scale word and decimals")
    said("About $1.50 million.", "About 1.5 million dollars.", "money, scale: no closing zero")
    said("A $5-million deal.", "A 5 million dollars deal.", "money, hyphen and scale word")
    said("It grew to $1.2T.", "It grew to 1.2 trillion dollars.", "money, trillions: was \"1.5%\"")
    said("Budgets of $10-20 million.", "Budgets of 10 to 20 million dollars.", "money range, scale word")
    said("It pays $10k-$20k a year.", "It pays 10 thousand to 20 thousand dollars a year.", "money range, two scales")
    said("Plans are $3.50-4.50 a seat.", "Plans are 3 dollars and 50 cents to 4 dollars and 50 cents a seat.",
         "money range, cents: \"3.50 to 4.50 dollars\" was 350 to 450")
    said("Sold $20 T-shirts and $20 more.", "Sold 20 dollars T-shirts and 20 dollars more.", "a word is not a scale")
    said("Pass $1 and $2 to the script; $0 is its name.", "Pass dollar 1 and dollar 2 to the script; dollar 0 is its name.",
         "shell arguments: \"and $2\" was lost")
    said("The price went from $1 to $2.", "The price went from 1 dollar to 2 dollars.", "prices are not arguments")
    said("It went from $1 to $2.", "It went from 1 dollar to 2 dollars.", "amounts without a word about scripts")
    said("The script costs $5 a month.", "The script costs 5 dollars a month.", "a script with a price")
    for (line, spoken) in [
        ("The script saved you $5 today.", "The script saved you 5 dollars today."),
        ("Bash scripts ran in CI and used $2 of credits.", "Bash scripts ran in CI and used 2 dollars of credits."),
        ("The parameter sweep used $8 of compute.", "The parameter sweep used 8 dollars of compute."),
        ("The script takes $8 of compute.", "The script takes 8 dollars of compute."),
        ("The variable rate went from $5 to $7.", "The variable rate went from 5 dollars to 7 dollars."),
        ("The script takes the rate from $5 to $7.", "The script takes the rate from 5 dollars to 7 dollars."),
        ("The function takes two arguments and refunds $5.", "The function takes two arguments and refunds 5 dollars."),
    ] {
        said(line, spoken, "money in a line with a word about scripts")
    }
    for (line, spoken) in [
        ("The script reads the path from $1.", "The script reads the path from dollar 1."),
        ("The script takes $1 and $2.", "The script takes dollar 1 and dollar 2."),
        ("If $1 is empty, the script stops.", "If dollar 1 is empty, the script stops."),
        ("The shell function uses $1 as the name.", "The shell function uses dollar 1 as the name."),
        ("The argument $2 is ignored.", "The argument dollar 2 is ignored."),
        ("awk prints $2.", "awk prints dollar 2."),
    ] {
        said(line, spoken, "a script's argument")
    }
    said("The script needs $10.", "The script needs 10 dollars.", "two digits are not an argument")
    said("5 - 3 = 2 and 10 - 4 is 6.", "5 minus 3 equals 2 and 10 minus 4 is 6.", "subtraction: was \"5 3, 2\"")
    said("3 - 5 = -2.", "3 minus 5 equals minus 2.", "subtraction below zero")
    said("The script saved $40 and $5.", "The script saved 40 dollars and 5 dollars.", "an amount among amounts is not an argument")
    said("The script moved $5 million.", "The script moved 5 million dollars.", "an amount with a scale is not an argument")
    said("Lines 10 - 20 are new.", "Lines 10 to 20 are new.", "a spaced range")
    said("Pages 10-20 is 11 pages.", "Pages 10 to 20 is 11 pages.", "a range before \"is\"")
    said("The clip is 5:00 minutes long.", "The clip is 5 minutes long.", "duration: was \"5 Zowern minutes\"")
    said("It lasts 2:00 hours.", "It lasts 2 hours.", "duration: was \"2,000 hours\"")
    said("Deploy at 14:00 hours.", "Deploy at 14 hundred hours.", "a 24-hour time, not a duration")
    said("WHO is it?", "W-H-O is it?", "WHO: was \"Oh is it?\"")
    said("Ask who did it.", "Ask who did it.", "lowercase who untouched")
    said("Check the TODO list and two TODOs.", "Check the to-do list and two to-dos.", "TODO: was \"total\"")
    said("Line one.\nLine two.", "Line one. Line two.", "one line")
    said("It\u{2019}s done.", "It's done.", "plain apostrophe")

    // A line without a letter or a digit is voiced as a noise of about a second (measured, 24 Dec
    // 2026: "-----", "***", "|---|---|" and three check marks), so it is not spoken.
    for line in ["...", "\u{2026}", "\u{2014}", "-----", "***", "|---|---|", "```", "?!", "$", "\u{2705}",
                 "\u{2705} \u{2705} \u{2705}", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", "\u{1F1EC}\u{1F1F7}",
                 "1\u{FE0F}\u{20E3}", "\u{2139}\u{FE0F}", "", " \n "] {
        check(!PocketText.hasWords(line), "\(line.debugDescription) has nothing to say")
    }
    for line in ["OK.", "3", "\u{E9}", "e\u{301}", "\u{BD}", "\u{2705} Done", "1\u{FE0F}\u{20E3} Install it", "```swift", "| 3 |",
                 "\u{2026}and then", "\u{D1}"] {
        check(PocketText.hasWords(line), "\(line.debugDescription) is still spoken")
    }

    // The six other languages: no English rewrite ("dollars", "o'clock" are English words), only one
    // line and the pause guard; English through the language entry point is the English pass.
    for (text, language) in [("Es kostet $5.99 um 2:00 PM.", "de"), ("Páginas 10-20.", "es"), ("C'est l'heure.", "fr")] {
        let got = PocketText.spoken(text, language: language)
        if got != text { failures.append("PocketText [\(language) untouched]: \(text.debugDescription) → \(got.debugDescription)") }
    }
    check(PocketText.spoken("Eins.\nZwei.", language: "de") == "Eins. Zwei.", "language text: one line")
    check(PocketText.spoken("It costs $5.99.", language: "en") == PocketText.spoken("It costs $5.99."), "language text: en is the English pass")
    let langLong = Array(repeating: "die Tests und die Dokumente", count: 20).joined(separator: " ") + "."
    check(PocketText.spoken(langLong, language: "de").contains(","), "language text: pause guard")

    // Pause guard: ordinary text byte for byte; only an over-long comma-less stretch is cut.
    let ordinary = "I checked the build, the tests and the release notes, and everything is ready to ship."
    check(PocketText.paced(ordinary) == ordinary, "paced: ordinary sentence unchanged")
    let long = Array(repeating: "the tests and the docs", count: 20).joined(separator: " ") + "."
    let paced = PocketText.paced(long)
    check(paced != long && paced.contains(","), "paced: long stretch gets a comma")
    check(paced.replacingOccurrences(of: ",", with: "") == long, "paced: only commas added")
    let stretches = paced.split(whereSeparator: { ",.".contains($0) })
    check(stretches.allSatisfy { $0.count <= PocketText.paceLimit }, "paced: every stretch within the limit")
    check(paced.contains(", and"), "paced: breaks before a conjunction")

    // MARK: WAV

    func header(rate: Int = 24_000, channels: Int = 1, bits: Int = 16, format: Int = 1) -> [UInt8] {
        func le32(_ v: Int) -> [UInt8] { (0..<4).map { UInt8((v >> (8 * $0)) & 0xFF) } }
        func le16(_ v: Int) -> [UInt8] { (0..<2).map { UInt8((v >> (8 * $0)) & 0xFF) } }
        // Size fields as the program writes them to a pipe: placeholders.
        return Array("RIFF".utf8) + le32(0xFFFF_FFFF) + Array("WAVEfmt ".utf8) + le32(16) + le16(format)
            + le16(channels) + le32(rate) + le32(rate * 2) + le16(2) + le16(bits) + Array("data".utf8) + le32(0xFFFF_FFFF)
    }
    func pcm(_ values: [Int16]) -> [UInt8] { values.flatMap { [UInt8(UInt16(bitPattern: $0) & 0xFF), UInt8(UInt16(bitPattern: $0) >> 8)] } }

    // 0.5 s of silence, then a tone: the lead is trimmed to 0.1 s.
    let silence = [Int16](repeating: 0, count: 12_000)
    let tone = (0..<4_800).map { Int16(16_000 * sin(Double($0) * 0.2)) }
    if let s = try? PocketWAV.samples(fromWAV: Data(header() + pcm(silence + tone)), gainDB: 0) {
        let lead = s.prefix { abs($0) < 0.001 }.count
        check(abs(lead - 2_400) <= 240, "WAV: leading quiet trimmed to ~0.1 s (got \(lead) samples)")
        check(s.count >= 4_800 && s.count < 12_000 + 4_800, "WAV: tone kept, most silence gone")
    } else { failures.append("Pocket: WAV: valid clip rejected") }
    // Gain: +6 dB doubles, and is clipped.
    if let s = try? PocketWAV.samples(fromWAV: Data(header() + pcm([8_192, 30_000])), gainDB: 6.0206) {
        check(abs(s[0] - 0.5) < 0.001, "WAV: +6 dB doubles")
        check(s[1] == 1, "WAV: gain clipped at full scale")
    } else { failures.append("Pocket: WAV: gain clip rejected") }
    // All-silent: kept as is, not emptied.
    if let s = try? PocketWAV.samples(fromWAV: Data(header() + pcm([0, 0, 0])), gainDB: 0) {
        check(s.count == 3, "WAV: silence stays silence")
    }
    // A text's last clip ends with its sound: 0.1 s of the quiet after it is kept, the quiet inside it all.
    let voiced = (0..<4_800).map { Float(sin(Double($0) * 0.2)) * 0.5 }
    let breath = (0..<11_040).map { Float(sin(Double($0) * 0.2)) * 0.002 }   // 0.46 s at −57 dBFS, what Pocket leaves
    let spoken = voiced + breath + voiced
    let ended = PocketWAV.endingWithSound(spoken + breath)
    check(abs(ended.count - spoken.count - 2_400) <= 240 && ended.starts(with: spoken),
          "WAV: the last clip ends 0.1 s after its sound (got \(ended.count - spoken.count) samples)")
    // A soft end of a word, −48 dBFS, is sound.
    let soft = voiced + (0..<4_800).map { Float(sin(Double($0) * 0.2)) * 0.0056 }
    check(PocketWAV.endingWithSound(soft + breath).starts(with: soft), "WAV: a word's soft end is kept")
    check(PocketWAV.endingWithSound(spoken) == spoken, "WAV: a clip that ends on a sound stays whole")
    check(PocketWAV.endingWithSound(breath) == breath && PocketWAV.endingWithSound([]).isEmpty
          && PocketWAV.endingWithSound([0, 0, 0]).count == 3, "WAV: a clip with no sound stays whole")
    for (name, bad) in [("44.1 kHz", header(rate: 44_100)), ("stereo", header(channels: 2)),
                        ("float", header(format: 3)), ("8-bit", header(bits: 8))] {
        check((try? PocketWAV.samples(fromWAV: Data(bad + pcm([1, 2])), gainDB: 0)) == nil, "WAV: \(name) refused")
    }
    check((try? PocketWAV.samples(fromWAV: Data(header()), gainDB: 0)) == nil, "WAV: no audio refused")
    check((try? PocketWAV.samples(fromWAV: Data("not a wav at all, clearly not".utf8), gainDB: 0)) == nil, "WAV: junk refused")
    // Round trip through the writer.
    let written = PocketWAV.wav([0, 0.5, -0.5, 2, .nan])
    check(written.count == 44 + 10, "WAV writer: size")
    if let back = try? PocketWAV.samples(fromWAV: written, gainDB: 0) {
        // The writer emits a real header; trimming keeps everything here (quiet ≤ 0.1 s).
        check(back.count == 5 && abs(back[1] - 0.5) < 0.001 && back[3] == 1 && back[4] == 0, "WAV writer: round trip, clip, NaN→0")
    } else { failures.append("Pocket: WAV writer output not readable") }

    // MARK: one run

    let argv = PocketTTS.arguments(program: "/A/OW.app/Contents/Helpers/pocket-tts", config: "/P/english.yaml",
                                   voice: "/A/OW.app/Contents/Resources/pocket/heart.safetensors",
                                   pocketFolder: "/P", app: "/A/OW.app", home: "/Users/u")
    check(argv.first == "/usr/bin/sandbox-exec" && argv[1] == "-p" && argv[2] == PocketTTS.sandboxProfile, "argv: sandboxed")
    check(argv.contains("PROGRAM_FILE=/A/OW.app/Contents/Helpers/pocket-tts") && argv.contains("HOME_DIR=/Users/u")
          && argv.contains("POCKET=/P") && argv.contains("APP=/A/OW.app"), "argv: sandbox params")
    let tail = Array(argv.drop { $0 != "/A/OW.app/Contents/Helpers/pocket-tts" })
    check(tail.count > 1 && tail[1] == "generate" && tail.contains("--quantize") && tail.contains("-q"), "argv: generate, int8, quiet")
    check(tail.suffix(4) == ["--text", "-", "--output-path", "-"], "argv: stdin text, stdout WAV")
    check(PocketTTS.sandboxProfile.contains("(deny network*)") && PocketTTS.sandboxProfile.contains("(deny file-write*)")
          && PocketTTS.sandboxProfile.contains("(deny process-exec*)"), "sandbox: no network, no writes, no exec")
    let env = PocketTTS.environment(pocketFolder: "/P")
    check(env == ["PATH": "/usr/bin:/bin", "HOME": "/P", "RAYON_NUM_THREADS": "2", "HF_HUB_OFFLINE": "1"], "env: exactly these")
    check(PocketTTS.runSeconds(for: "") == 2 && abs(PocketTTS.runSeconds(for: String(repeating: "x", count: 1500)) - 17) < 0.001,
          "run budget: 2 s + 10 ms/char")
    let config = PocketTTS.english.configText(weights: "/P/model.safetensors", tokenizer: "/P/it's/tokenizer.json")
    check(config.contains("weights_path: '/P/model.safetensors'"), "config: weights path quoted")
    check(config.contains("tokenizer_path: '/P/it''s/tokenizer.json'"), "config: quote doubled")
    check(config.contains("sample_rate: 24000") && !config.contains("{weights}") && !config.contains("{tokenizer}"), "config: filled")

    // MARK: rest policy

    var h = PocketHealth()
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    h.recordFailure(at: t0); h.recordFailure(at: t0)
    check(!h.isResting(at: t0), "health: two failures don't rest it")
    h.recordFailure(at: t0)
    check(h.isResting(at: t0.addingTimeInterval(59)) && !h.isResting(at: t0.addingTimeInterval(61)), "health: third failure rests 1 min")
    for _ in 0..<3 { h.recordFailure(at: t0) }
    check(h.isResting(at: t0.addingTimeInterval(299)) && !h.isResting(at: t0.addingTimeInterval(301)), "health: next rest 5 min")
    for _ in 0..<3 { h.recordFailure(at: t0) }
    for _ in 0..<3 { h.recordFailure(at: t0) }
    check(h.isResting(at: t0.addingTimeInterval(1799)) && !h.isResting(at: t0.addingTimeInterval(1801)), "health: then 30 min, capped")
    h.recordSuccess()
    check(!h.isResting(at: t0) && h.consecutiveFailures == 0 && h.restsTaken == 0, "health: success clears everything")

    // Downloads wait after a single failure (review: a failed fetch was retried on every sentence).
    var d = PocketHealth(failuresBeforeRest: 1)
    d.recordFailure(at: t0)
    check(d.isResting(at: t0.addingTimeInterval(30)) && !d.isResting(at: t0.addingTimeInterval(61)), "download backoff: one failure waits 1 min")
    d.recordFailure(at: t0)
    check(d.isResting(at: t0.addingTimeInterval(299)), "download backoff: then 5 min")
    check(PocketHealth(failuresBeforeRest: 0).failuresBeforeRest == 1, "health: threshold floors at 1")

    return failures
}
