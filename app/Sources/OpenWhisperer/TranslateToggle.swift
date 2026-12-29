import AppKit
import OpenWhispererKit

/// The one place "Translate to English" is turned on or off.
///
/// Two surfaces offer it — the menubar dropdown and Settings → Advanced (a third, the banner of a
/// failed model in General, only switches it off) — and both must ask
/// for the same consent before the same ~948 MB download, so the flow lives here rather than
/// being written twice.
///
/// Why consent at all: enabling translation **swaps the speech model**. The shipped turbo
/// checkpoint cannot translate (OpenAI excluded translation data from its fine-tune; it
/// returns the source language verbatim), so translating means downloading and ANE-compiling
/// a second, non-turbo checkpoint. Asking here — rather than letting the next dictation
/// trigger it lazily — is also what keeps that multi-minute cold load away from the
/// transcription watchdog, which would otherwise cancel the first translated sentence.
enum TranslateToggle {

    /// Apply a requested on/off change, prompting first when enabling would require a
    /// download. Returns the value actually applied, so a caller driving a checkbox can
    /// settle its own state (a cancelled prompt leaves translation off).
    @discardableResult
    @MainActor
    static func request(_ enable: Bool, on dictationManager: DictationManager) -> Bool {
        if enable, !SpeechTranscriber.isModelCached(.translating), !confirmDownload() {
            return dictationManager.translateToEnglish   // cancelled — nothing changes
        }
        dictationManager.setTranslate(enable)
        return enable
    }

    /// `NSAlert` rather than a SwiftUI `.alert`: it is what the rest of this app's confirms
    /// use, and it works identically from the menubar (which has no view to attach a sheet to).
    @MainActor
    private static func confirmDownload() -> Bool {
        let alert = NSAlert()
        ThemeManager.styleAlert(alert)
        alert.alertStyle = .informational
        alert.messageText = TranslationModelText.question
        alert.informativeText = TranslationModelText.explanation
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
