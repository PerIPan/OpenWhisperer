import Foundation

/// The Pi extension Pi runs is a copy (`~/.pi/agent/extensions/openwhisperer.ts`), made by Connect
/// (`ConfigManager.applyToPi`). An app upgrade did not refresh it, so an old copy went on telling
/// the model what an old app did — the 31-language map, the first-character personas, a speed —
/// and hook/Pi parity held only for the bundled file. At launch the app replaces a stale copy.
public enum PiExtensionCopy {
    /// True when Pi is connected (a copy is installed) and that copy differs from the one bundled
    /// with this app. Nothing bundled (`swift run`) or nothing installed: nothing to refresh.
    public static func isStale(installed: Data?, bundled: Data?) -> Bool {
        guard let installed, let bundled, !bundled.isEmpty else { return false }
        return installed != bundled
    }
}
