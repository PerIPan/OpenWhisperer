import Foundation

/// What the app says about the second speech model, the one that translates (`STTModelChoice`):
/// before its download, during it, while it gets ready, and when it failed.
///
/// Through 2.2.1 the first texts said that dictation is unavailable meanwhile. It never is: during
/// the download the normal model types what is said (`TranslationDownload`), and what is dictated
/// during the preparation waits for the model.
public enum TranslationModelText {
    public static let untilDownloaded = "Until it is on this Mac, dictation is typed as spoken, not translated."
    public static let dictationWaits = "A dictation made meanwhile is typed when the model is ready."
    private static let size = STTModelChoice.translating.approximateDownloadDescription

    /// Asked before the download, from the menu and from Settings → Advanced.
    public static let question = "Download the translation model?"
    public static let explanation = "Translating needs a second speech model. The one used by default can't translate.\n\n"
        + "Downloaded once, \(size). " + untilDownloaded + " Then it is prepared for a few minutes. " + dictationWaits

    /// The speech model's status during the download; the first sentence is the menu's line.
    public static func downloading(percent: Int?) -> String {
        "Downloading the translation model… " + (percent.map { "\($0)% of \(size). " } ?? "one-time, \(size). ") + untilDownloaded
    }

    /// Settings → Advanced, when the normal model is not loaded yet either.
    public static let downloadComesNext = "The translation model is downloaded once the normal speech model is ready. " + untilDownloaded

    /// The status once the files are here and the normal model has made room.
    public static let preparing = "Download done. Preparing the translation model… The first time this takes a few minutes."

    /// Settings → Advanced, under the checkbox, while the model loads.
    public static let gettingReady = "Getting the translation model ready. The first time it is downloaded, \(size), "
        + "and prepared for a few minutes. " + dictationWaits

    /// The download broke off: the status, and once in the overlay.
    public static func notDownloaded(_ error: Error) -> String {
        "The translation model was not downloaded: \(reason(for: error)). Dictation is typed as spoken, not translated."
    }

    /// macOS's own words where it has any ("the Internet connection appears to be offline", a full
    /// disk); the downloader's own errors are codes.
    static func reason(for error: Error) -> String {
        guard [NSURLErrorDomain, NSCocoaErrorDomain, NSPOSIXErrorDomain].contains((error as NSError).domain) else {
            return "Hugging Face could not be reached or did not send it, perhaps because of a firewall"
        }
        let words = error.localizedDescription
        return words.prefix(1).lowercased() + words.dropFirst().trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    /// In the overlay after a dictation made while the files are not here: the user asked for
    /// English and got what was said.
    public static let typedAsSpoken = "Typed as spoken: the translation model is not on this Mac yet."

    /// Settings → Dictation, under Language, which is ignored while translation is on: who switches it
    /// on speaks or hears another language than the one chosen there.
    public static let languageDetected = "the spoken language is detected automatically, so this setting is ignored. Turn it off in Advanced, or in the menu bar."
    public static let translating = "Translating to English: " + languageDetected
    public static let notTranslatingYet = "Translate to English is on, but its model is not on this Mac yet. Until it is, dictation is typed as spoken: " + languageDetected

    /// Settings → General, in the banner of a speech model that failed to load. Without it nothing
    /// there says that the model for normal dictation may be fine, and one click away.
    public static let failedNote = "This is the model for Translate to English. Switched off, dictation goes back to the normal speech model."
    public static let switchOff = "Switch Off Translate to English"
}
