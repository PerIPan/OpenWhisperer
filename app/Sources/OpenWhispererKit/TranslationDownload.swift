/// The files of the translation model, while the normal speech model goes on working in its place.
///
/// Through 2.2.1 the normal model was dropped before that download. Whoever switched "Translate to
/// English" off during it got dictation back only when the download and the preparation after it
/// were over: ten minutes and more on a slow line.
public enum TranslationDownload: Equatable, Sendable {
    /// Nothing is fetched beside a working model: the model asked for is the one loaded or loading.
    case none
    /// On its way, or the next thing to do once the normal model is loaded.
    case running
    /// It broke off. The normal model goes on working until the user tries again or switches off.
    case failed

    /// Whether the files of `wanted` are fetched first, before the normal model is dropped for it.
    /// - Parameter normalModelWorks: it is loaded, or can be, and has not just failed to load.
    public static func comesFirst(for wanted: STTModelChoice, isOnDisk: Bool, normalModelWorks: Bool) -> Bool {
        wanted == .translating && !isOnDisk && normalModelWorks
    }
}
