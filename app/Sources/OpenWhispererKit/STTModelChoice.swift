import Foundation

/// Which Whisper checkpoint dictation loads, and why the app needs two of them.
///
/// **The default turbo checkpoint cannot translate.** OpenAI's `large-v3-turbo` fine-tune
/// deliberately excluded translation data, so `DecodingOptions.task = .translate` returns
/// byte-identical *source-language* text rather than English. Measured on hardware
/// 2026-09-29 — Spanish in, the same Spanish out, no error, no warning. The `<|translate|>`
/// token exists in its vocabulary; only the training is missing. So "Translate to English"
/// swaps the active model to a non-turbo build, which is ~2.4x slower to decode but does
/// translate. See `docs/superpowers/specs/2026-09-29-translate-to-english-design.md`.
///
/// Only ONE is ever resident: the app's model-status surfaces (`sttModelReady`, the menubar
/// hourglass, the overlay headline, Diagnostics) are all single-valued, and holding two
/// models would make every one of them misreport. Swapping costs ~1.7 s once both are
/// ANE-compiled.
public enum STTModelChoice: String, Sendable, Equatable, CaseIterable {
    /// large-v3 **turbo** — 4 decoder layers, ~0.8 s per clip. Cannot translate.
    case fast
    /// large-v3, quantized — 32 decoder layers, ~2.0 s per clip. Translates X→English.
    case translating

    /// WhisperKit variant id, as published under `argmaxinc/whisperkit-coreml`.
    ///
    /// **Both MUST stay in the large-v3 family.** `SpeechTranscriber.loadWhisperKit` hardcodes
    /// `tokenizerFolder` to `openai/whisper-large-v3`, and WhisperKit takes the first folder
    /// holding a `tokenizer.json` rather than consulting `tokenizerNameForVariant`. large-v3's
    /// vocabulary added `<|yue|>` = 50358, shifting every later special token: `<|translate|>`
    /// = 50359, `<|transcribe|>` = 50360. In a *non*-v3 vocabulary id 50359 IS `<|transcribe|>`,
    /// so prefill would request translate, the decoder would hear transcribe, and the output
    /// would be untranslated source text — silently reproducing the very bug this enum exists
    /// to fix, with nothing thrown (`download: false` never validates the tokenizer).
    /// Introducing e.g. `openai_whisper-small` requires making `tokenizerFolder` model-derived
    /// FIRST.
    public var modelName: String {
        switch self {
        case .fast: return "openai_whisper-large-v3-v20240930_turbo"
        case .translating: return "openai_whisper-large-v3_947MB"
        }
    }

    /// Shown in Settings → Advanced and the General tab's engine row. Kept short; the raw
    /// variant id is unreadable.
    public var displayName: String {
        switch self {
        case .fast: return "WhisperKit large-v3 turbo"
        case .translating: return "WhisperKit large-v3 (translating)"
        }
    }

    /// Approximate download size, for the consent prompt. Measured from the published repo
    /// 2026-09-29; used only in user-facing copy, never in logic.
    public var approximateDownloadMB: Int {
        switch self {
        case .fast: return 1500
        case .translating: return 948
        }
    }

    /// Human-readable download size for status copy ("about 1.5 GB"). Derived from
    /// `approximateDownloadMB` so the figure can never drift from it — the old copy
    /// hardcoded "~1.5 GB" in several places and was already wrong for a second model.
    public var approximateDownloadDescription: String {
        let mb = approximateDownloadMB
        if mb >= 1000 {
            let gb = Double(mb) / 1000.0
            return "about \(String(format: "%.1f", gb)) GB"
        }
        return "about \(mb) MB"
    }

    /// All files of the model together, for the percent of its download. From Hugging Face's listing
    /// of the two published folders, 24 files and 17, read on 29 Dec 2026.
    var downloadBytes: Int {
        switch self {
        case .fast: return 1_638_464_446
        case .translating: return 948_108_786
        }
    }

    /// How far the download is, from 0 to 1: the bytes that are here against all of them. WhisperKit
    /// counts files instead, each alike. Two large files hold more than 98% of the bytes, so its
    /// figure ran up over the small ones and then almost stood still for minutes.
    ///
    /// At most 0.99 until the downloader says that it is over: should the published files change
    /// their size, the figure is a little off, and still never says "done" too early.
    public func downloadedFraction(bytesHere: Int, isOver: Bool) -> Double {
        isOver ? 1 : min(0.99, Double(bytesHere) / Double(downloadBytes))
    }

    /// Size of the audio encoder's weights, from the published repo.
    var encoderBytes: Int {
        switch self {
        case .fast: return 1_273_974_400
        case .translating: return 353_908_416
        }
    }

    /// Whether the audio encoder must run on the GPU instead of the Neural Engine, WhisperKit's
    /// default. Two cases:
    /// - **M6** (Pro and Max too): preparing the encoder for the Neural Engine ran for more than
    ///   15 minutes and filled the disk. On the GPU it loads in 2.3 s (measured, 2026-12-24).
    /// - **M1 to M3 on macOS 27 and later:** a Core ML model over 1 GB silently falls back to the
    ///   CPU (WhisperKit 1.2.0's release notes; Apple FB26029651).
    ///
    /// The text decoder stays on the Neural Engine everywhere.
    /// - Parameter chip: `machdep.cpu.brand_string`, e.g. "Apple M3 Pro".
    public func encoderNeedsGPU(chip: String, macOS: Int) -> Bool {
        let family = "Apple M"
        guard chip.hasPrefix(family),
              let generation = Int(chip.dropFirst(family.count).prefix(while: \.isNumber)) else { return false }
        switch generation {
        case 6: return true
        case 1...3: return macOS >= 27 && encoderBytes > 1_000_000_000
        default: return false
        }
    }

    /// Whether `folder` holds the whole model. The downloader moves files in one at a time, so the
    /// folder itself is there after the first small one.
    public func isDownloaded(in folder: URL) -> Bool {
        neededFiles.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    /// The two rules differ on purpose.
    /// - **The translating model:** every file its load opens. The normal model works until this one
    ///   takes its place, and a part of it can't be loaded: without network, dictation would be gone.
    ///   WhisperKit 1.2.0 loads these three parts (`loadModelComponents`), and all nine files are in
    ///   the published folder (read on 29 Dec 2026). `config.json` and the others are left out: the
    ///   load does not read them.
    /// - **The normal model:** the two large files, as always. More would gain nothing, as no other
    ///   model works in its place, and an installed copy must never read as not downloaded.
    private var neededFiles: [String] {
        switch self {
        case .fast:
            return ["AudioEncoder", "TextDecoder"].map { "\($0).mlmodelc/weights/weight.bin" }
        case .translating:
            return ["MelSpectrogram", "AudioEncoder", "TextDecoder"].flatMap { part in
                ["coremldata.bin", "model.mil", "weights/weight.bin"].map { "\(part).mlmodelc/\($0)" }
            }
        }
    }

    /// Whether `DecodingOptions.task = .translate` actually does anything on this checkpoint.
    public var canTranslate: Bool { self == .translating }

    /// The model the `stt_translate` pref selects. The single place that mapping lives.
    public static func forTranslate(_ translate: Bool) -> STTModelChoice {
        translate ? .translating : .fast
    }

    /// The model the app loads when nothing is stored.
    public static let `default`: STTModelChoice = .fast
}
