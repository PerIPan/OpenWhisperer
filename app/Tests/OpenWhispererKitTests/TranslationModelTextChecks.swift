import OpenWhispererKit

/// What the app says about the model of "Translate to English".
func translationModelTextFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("TranslationModelText: \(label)") }
    }
    let size = STTModelChoice.translating.approximateDownloadDescription
    for (name, text) in [("the question", TranslationModelText.explanation), ("Settings", TranslationModelText.gettingReady)] {
        // Consent to a download names its size, once, and that it comes once.
        check("\(name) must name the size of the download", text.components(separatedBy: size).count == 2)
        // `startTranscription` waits for the model, so what is said meanwhile is not lost.
        check("\(name) must say what happens to a dictation made meanwhile", text.hasSuffix(TranslationModelText.dictationWaits))
        check("\(name) must not call dictation unavailable", !text.contains("unavailable"))
    }
    check("the question must say why a second model", TranslationModelText.explanation.contains("can't translate"))
    check("the note names the setting as the menu does, and its way out",
          TranslationModelText.failedNote.contains("Translate to English") && TranslationModelText.switchOff.contains("Translate to English"))
    for text in [TranslationModelText.explanation, TranslationModelText.gettingReady, TranslationModelText.failedNote] {
        check("no dash as punctuation: \(text)", !text.contains(" — ") && !text.contains(" - "))
    }
    return failures
}
