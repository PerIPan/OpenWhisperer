/// What the app says about the second speech model, the one that translates (`STTModelChoice`):
/// before its download, while it gets ready, and when it failed to load.
///
/// Through 2.2.1 the first two said that dictation is unavailable meanwhile. It is not: what is
/// dictated waits for the model and is typed then.
public enum TranslationModelText {
    public static let dictationWaits = "A dictation made meanwhile is typed when the model is ready."
    private static let size = STTModelChoice.translating.approximateDownloadDescription

    /// Asked before the download, from the menu and from Settings → Advanced.
    public static let question = "Download the translation model?"
    public static let explanation = "Translating needs a second speech model. The one used by default can't translate.\n\n"
        + "Downloaded once, \(size), then prepared for a few minutes. " + dictationWaits

    /// Settings → Advanced, under the checkbox.
    public static let gettingReady = "Getting the translation model ready. The first time it is downloaded, \(size), "
        + "and prepared for a few minutes. " + dictationWaits

    /// Settings → General, in the banner of a speech model that failed to load. Without it nothing
    /// there says that the model for normal dictation may be fine, and one click away.
    public static let failedNote = "This is the model for Translate to English. Switched off, dictation goes back to the normal speech model."
    public static let switchOff = "Switch Off Translate to English"
}
