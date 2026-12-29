import Foundation
import OpenWhispererKit

/// Checks for `STTModelChoice` — the two-checkpoint mapping behind "Translate to English".
///
/// The load-bearing assertion is the large-v3 family guard: `SpeechTranscriber` hardcodes the
/// tokenizer folder, so a non-v3 variant would silently decode `<|translate|>` (50359) as
/// `<|transcribe|>` and emit untranslated text — the exact failure the swap exists to fix.
func sttModelChoiceFailures() -> [String] {
    var failures: [String] = []

    // The pref mapping, in both directions.
    if STTModelChoice.forTranslate(false) != .fast {
        failures.append("STTModelChoice.forTranslate(false): expected .fast")
    }
    if STTModelChoice.forTranslate(true) != .translating {
        failures.append("STTModelChoice.forTranslate(true): expected .translating")
    }

    // Only the translating build may claim translation — the whole point of the type.
    if STTModelChoice.fast.canTranslate {
        failures.append("STTModelChoice.fast.canTranslate: turbo cannot translate (measured 2026-09-29)")
    }
    if !STTModelChoice.translating.canTranslate {
        failures.append("STTModelChoice.translating.canTranslate: expected true")
    }

    // The default must be the fast path: translation is opt-in and costs a ~948 MB download.
    if STTModelChoice.default != .fast {
        failures.append("STTModelChoice.default: got \(STTModelChoice.default); expected .fast")
    }

    // GUARD: every variant must be large-v3 family, because loadWhisperKit pins
    // tokenizerFolder to openai/whisper-large-v3. A non-v3 vocabulary shifts the special
    // tokens by one (large-v3 added <|yue|>), so <|translate|> would decode as
    // <|transcribe|> and the model would silently emit untranslated source text.
    for choice in STTModelChoice.allCases where !choice.modelName.contains("large-v3") {
        failures.append("""
            STTModelChoice.\(choice).modelName: "\(choice.modelName)" is not a large-v3 variant. \
            SpeechTranscriber hardcodes tokenizerFolder to openai/whisper-large-v3; a non-v3 \
            vocabulary shifts <|translate|> onto <|transcribe|> and translation silently no-ops. \
            Make tokenizerFolder model-derived before adding this variant.
            """)
    }

    // The two variants must actually differ, or swapping is a no-op that looks like it works.
    if STTModelChoice.fast.modelName == STTModelChoice.translating.modelName {
        failures.append("STTModelChoice: fast and translating resolve to the same model name")
    }

    // The translating variant must not be a checkpoint that cannot translate. The word
    // "turbo" alone is NOT a reliable discriminator in either direction:
    //   - `openai_whisper-large-v3-v20240930_626MB` IS a turbo build (WhisperKit's README
    //     lists it as "Large v3 Turbo (compressed)") and contains no "turbo";
    //   - `openai_whisper-large-v2_turbo_955MB` exists although OpenAI never shipped a
    //     large-v2 turbo.
    // `v20240930` is the tag that actually identifies the 4-decoder-layer turbo release.
    // `distil-*` models are English-only distillations and equally cannot translate.
    let cannotTranslate = ["turbo", "v20240930", "distil"]
    for marker in cannotTranslate where STTModelChoice.translating.modelName.contains(marker) {
        failures.append("""
            STTModelChoice.translating.modelName: "\(STTModelChoice.translating.modelName)" \
            contains "\(marker)", which marks a checkpoint that cannot translate. Measured \
            2026-09-29: task=.translate on a turbo build returns byte-identical source text, \
            no error. Distilled builds are English-only. Picking one here silently restores \
            the bug this type exists to prevent.
            """)
    }

    // ...and the fast variant must remain a turbo build, or plain dictation loses its speed.
    if !STTModelChoice.fast.modelName.contains("v20240930") {
        failures.append("""
            STTModelChoice.fast.modelName: "\(STTModelChoice.fast.modelName)" is not the \
            v20240930 turbo release; plain dictation would decode several times slower.
            """)
    }

    // Display names must be distinct and non-empty; they are shown in Advanced + General,
    // where a stale/blank model name has already shipped wrong once (see GeneralTab).
    for choice in STTModelChoice.allCases where choice.displayName.isEmpty {
        failures.append("STTModelChoice.\(choice).displayName: empty")
    }
    if STTModelChoice.fast.displayName == STTModelChoice.translating.displayName {
        failures.append("STTModelChoice: both variants share a displayName")
    }

    // Sanity on the copy figure — it drives a consent prompt asking for ~1 GB of the user's disk.
    for choice in STTModelChoice.allCases where choice.approximateDownloadMB <= 0 {
        failures.append("STTModelChoice.\(choice).approximateDownloadMB: must be positive")
    }

    // The size copy must be derived, not hardcoded — it feeds a consent prompt and the
    // launch status line, and a stale figure has already shipped once in this app.
    if STTModelChoice.translating.approximateDownloadDescription != "about 948 MB" {
        failures.append("""
            STTModelChoice.translating.approximateDownloadDescription: got \
            "\(STTModelChoice.translating.approximateDownloadDescription)"; expected "about 948 MB"
            """)
    }
    if STTModelChoice.fast.approximateDownloadDescription != "about 1.5 GB" {
        failures.append("""
            STTModelChoice.fast.approximateDownloadDescription: got \
            "\(STTModelChoice.fast.approximateDownloadDescription)"; expected "about 1.5 GB"
            """)
    }

    // The percent of a download: of the bytes, and never "done" before the downloader says so.
    let fractions: [(choice: STTModelChoice, bytes: Int, isOver: Bool, percent: Int)] = [
        (.translating, 0, false, 0), (.translating, 474_054_393, false, 50), (.translating, 353_908_416, false, 37),
        (.translating, 948_108_786, false, 99), (.translating, 2_000_000_000, false, 99),
        (.translating, 948_108_786, true, 100), (.translating, 940_000_000, true, 100),
        // Not of the "about 1.5 GB" the texts say: that one would be over at 92%.
        (.fast, 1_500_000_000, false, 91), (.fast, 1_638_464_446, false, 99), (.fast, 1_638_464_446, true, 100),
    ]
    for f in fractions {
        let got = Int(f.choice.downloadedFraction(bytesHere: f.bytes, isOver: f.isOver) * 100)
        if got != f.percent {
            failures.append("STTModelChoice.\(f.choice).downloadedFraction(\(f.bytes) bytes, over: \(f.isOver)): \(got)%, expected \(f.percent)%")
        }
    }

    // Where the audio encoder runs. Wrong on an M6, it fills the disk; wrong on an M1 to M3 with
    // macOS 27, dictation runs on the CPU.
    let units: [(chip: String, macOS: Int, fast: Bool, translating: Bool)] = [
        ("Apple M6", 26, true, true), ("Apple M6", 27, true, true), ("Apple M6 Pro", 27, true, true),
        ("Apple M6 Max", 28, true, true),
        ("Apple M1", 26, false, false), ("Apple M1", 27, true, false), ("Apple M1 Ultra", 27, true, false),
        ("Apple M2 Pro", 27, true, false), ("Apple M3", 28, true, false), ("Apple M3 Max", 15, false, false),
        ("Apple M4", 27, false, false), ("Apple M5 Pro", 27, false, false),
        ("Apple M10", 27, false, false), ("Apple M16", 27, false, false),
        ("Apple processor", 27, false, false), ("", 27, false, false),
    ]
    for unit in units {
        for (choice, want) in [(STTModelChoice.fast, unit.fast), (.translating, unit.translating)]
        where choice.encoderNeedsGPU(chip: unit.chip, macOS: unit.macOS) != want {
            failures.append("STTModelChoice.\(choice).encoderNeedsGPU(\(unit.chip.debugDescription), macOS \(unit.macOS)): expected \(want)")
        }
    }

    // A half-finished download is not a download. The files come in any order, so each one that the
    // translating model's load opens is taken away once: without it, a Retry with no network would
    // give up the working model for one that can't load.
    let weights = ["AudioEncoder.mlmodelc/weights/weight.bin", "TextDecoder.mlmodelc/weights/weight.bin"]
    let opened = ["MelSpectrogram", "AudioEncoder", "TextDecoder"].flatMap { part in
        ["coremldata.bin", "model.mil", "weights/weight.bin"].map { "\(part).mlmodelc/\($0)" }
    }
    func isDownloaded(_ choice: STTModelChoice, _ files: [String]) -> Bool {
        var result = false
        withTemporaryFolder { folder in
            for file in files {
                let url = folder.appendingPathComponent(file)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data([1]).write(to: url)
            }
            result = choice.isDownloaded(in: folder)
        }
        return result
    }
    for missing in opened where isDownloaded(.translating, opened.filter { $0 != missing } + ["config.json"]) {
        failures.append("STTModelChoice.translating.isDownloaded: true without \(missing)")
    }
    // Not the files the load does not open: such a model works, and would be fetched again.
    if !isDownloaded(.translating, opened) {
        failures.append("STTModelChoice.translating.isDownloaded: false with all nine files the load opens")
    }
    // The normal model's rule never becomes stricter: copies installed long ago are read by it.
    if !isDownloaded(.fast, weights) {
        failures.append("STTModelChoice.fast.isDownloaded: false with both weight files there")
    }
    for missing in weights where isDownloaded(.fast, opened.filter { $0 != missing } + ["config.json"]) {
        failures.append("STTModelChoice.fast.isDownloaded: true without \(missing)")
    }

    return failures
}
