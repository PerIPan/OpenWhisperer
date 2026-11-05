import Foundation
import OpenWhispererKit

/// Whether a voice's files are already on disk.
///
/// One definition for the Settings → Voice picker's download badge and the `list_voices` MCP
/// tool, so the picker never promises a download state the server disagrees with.
enum VoiceCache {
    /// Heart ships with the app; a stock English voice is cached once its file is on disk; a
    /// six-language voice once its file and its language's model are (`PocketSpeaker.isCached`).
    /// Any other id — a removed engine's included (3 Nov 2026) — is not a voice the picker offers.
    static func isCached(_ voice: String) -> Bool {
        PocketTTS.voice(forID: voice).map(PocketSpeaker.isCached) ?? false
    }
}
