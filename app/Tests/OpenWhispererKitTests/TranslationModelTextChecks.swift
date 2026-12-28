import Foundation
import OpenWhispererKit

/// What the app says about the model of "Translate to English".
func translationModelTextFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("TranslationModelText: \(label)") }
    }
    let size = STTModelChoice.translating.approximateDownloadDescription
    let downloading = TranslationModelText.downloading(percent: 42), firstMoment = TranslationModelText.downloading(percent: nil)
    for (name, text) in [("the question", TranslationModelText.explanation), ("Settings", TranslationModelText.gettingReady)] {
        // Consent to a download names its size, once, and that it comes once.
        check("\(name) must name the size of the download", text.components(separatedBy: size).count == 2)
        // `startTranscription` waits for the model, so what is said meanwhile is not lost.
        check("\(name) must say what happens to a dictation made meanwhile", text.hasSuffix(TranslationModelText.dictationWaits))
        check("\(name) must not call dictation unavailable", !text.contains("unavailable"))
    }
    check("the question must say why a second model", TranslationModelText.explanation.contains("can't translate"))

    // During the download the normal model works (`TranslationDownload`): who switched translation on
    // must read that what he says is typed as spoken, wherever the app speaks of the download.
    let untilThen = TranslationModelText.untilDownloaded
    check("until its model is here, dictation is typed as spoken, not translated",
          untilThen.contains("typed as spoken") && untilThen.contains("not translated"))
    for (name, text) in [("the question", TranslationModelText.explanation), ("the status", downloading),
                         ("the status at first", firstMoment), ("Settings, before it begins", TranslationModelText.downloadComesNext)] {
        check("\(name) must say what a dictation becomes during the download", text.contains(untilThen))
    }
    check("the status says how far it is, and of how much",
          downloading.contains("42% of \(size)") && firstMoment.contains(size) && !firstMoment.contains("%"))
    check("nothing is promised as spoken once the files are here",
          !TranslationModelText.preparing.contains("as spoken") && TranslationModelText.preparing.hasPrefix("Download done."))
    check("Dictation says what is ignored, and whether anything is translated",
          [TranslationModelText.translating, TranslationModelText.notTranslatingYet].allSatisfy { $0.hasSuffix(TranslationModelText.languageDetected) }
            && TranslationModelText.languageDetected.contains("this setting is ignored")
            && TranslationModelText.notTranslatingYet.contains("typed as spoken") && !TranslationModelText.translating.contains("as spoken"))

    // Not downloaded: why, and what works. macOS's words where it has any, never a code.
    let offline = TranslationModelText.notDownloaded(URLError(
        .notConnectedToInternet, userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]))
    check("no connection is said in macOS's words",
          offline == "The translation model was not downloaded: the Internet connection appears to be offline. Dictation is typed as spoken, not translated.")
    let code = TranslationModelText.notDownloaded(NSError(domain: "Hub.Error", code: 4))
    check("an error without words names Hugging Face and the firewall, not its code",
          code.contains("Hugging Face") && code.contains("firewall") && !code.contains("Hub.Error") && !code.contains("4")
            && code.hasSuffix("Dictation is typed as spoken, not translated."))

    // When the files come first, before the normal model makes room.
    func first(_ wanted: STTModelChoice, onDisk: Bool = false, normal: Bool = true) -> Bool {
        TranslationDownload.comesFirst(for: wanted, isOnDisk: onDisk, normalModelWorks: normal)
    }
    check("the normal model works on during the download", first(.translating))
    check("files that are here are not fetched", !first(.translating, onDisk: true))
    check("without a normal model that works nothing is gained by waiting", !first(.translating, normal: false))
    check("the normal model itself never waits for the other one",
          !first(.fast) && !first(.fast, onDisk: true) && !first(.fast, normal: false))

    check("the note names the setting as the menu does, and its way out",
          TranslationModelText.failedNote.contains("Translate to English") && TranslationModelText.switchOff.contains("Translate to English"))
    for text in [TranslationModelText.explanation, TranslationModelText.gettingReady, TranslationModelText.failedNote,
                 downloading, firstMoment, TranslationModelText.preparing, TranslationModelText.downloadComesNext,
                 offline, code, TranslationModelText.typedAsSpoken, TranslationModelText.translating, TranslationModelText.notTranslatingYet] {
        check("no dash as punctuation: \(text)", !text.contains(" — ") && !text.contains(" - "))
    }
    return failures
}
