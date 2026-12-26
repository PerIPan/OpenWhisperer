import Foundation
import OpenWhispererKit

/// On-disk locations of everything OpenWhisperer downloads or compiles, with helpers to
/// total their size and wipe them — backing the "Delete models" maintenance button in
/// Settings → Advanced. Removing these forces a clean re-download + Neural-Engine recompile on
/// next use (the same reset that fixes a wedged/corrupt model cache).
enum ModelStorage {
    struct Location {
        let name: String
        let url: URL
    }

    /// Where the removed Kokoro and Supertonic-3 engines (owner, 3 Nov 2026) kept their files:
    /// three folders inside FluidAudio's shared cache (`OldVoiceFiles`, Kit — the whole cache is
    /// never touched, other apps keep models there). Not deleted automatically: Settings → Advanced
    /// offers "Remove old voice files…" while they exist (it lists them and asks first), "Delete
    /// models" includes them, and Diagnostics says they are there. Same treatment the Parakeet
    /// orphan got in 2026-07.
    static var removedEngineLocations: [Location] {
        OldVoiceFiles.folders(home: FileManager.default.homeDirectoryForCurrentUser)
            .map { Location(name: $0.name, url: $0.url) }
    }

    /// Bytes the removed engines' folders still take; 0 when they are gone. Settings → Advanced asks
    /// as it opens, so this looks in the home folder of `Paths`: the user's in the app, and an empty
    /// one in the picture modes, which must not show the files of whoever draws the pictures.
    static func removedEnginesSize() -> Int64 {
        OldVoiceFiles.size(home: Paths.agentFiles.home)
    }

    /// Remove only those folders (and FluidAudio's above them, if that left them empty). Asked for
    /// in Settings → Advanced, never on its own.
    static func deleteRemovedEngines() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        OldVoiceFiles.remove(home: home)
        NSLog("ModelStorage: removed the Kokoro and Supertonic-3 files from \(OldVoiceFiles.modelsFolder(home: home).path), as asked in Settings")
    }

    /// The caches OpenWhisperer populates: the Whisper STT model (WhisperKit's HF hub
    /// under Application Support), Pocket TTS's models and voices, and the compiled
    /// CoreML/ANE bytecode. The Kokoro/Supertonic-3 and Parakeet paths are orphans of
    /// removed engines and the Documents path a legacy Whisper location — all listed so
    /// "Delete models" reclaims them (it lists each and asks first); empty locations are hidden
    /// from the breakdown.
    ///
    /// The Whisper model itself is not here: `WhisperHub` (Kit) counts and deletes only this app's
    /// files in the two folders it can be in.
    static var locations: [Location] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            Location(
                // The models (English, and any of the six other languages used) and any stock
                // voices fetched; Heart and the program are in the app.
                name: "Pocket TTS models",
                url: Paths.pocketFolder),
        ] + removedEngineLocations + [
            Location(
                name: "Parakeet STT models (removed engine)",
                url: parakeetFolder),
            Location(
                // `swift run` builds cache under the executable name...
                name: "Compiled model cache",
                url: home.appendingPathComponent("Library/Caches/OpenWhisperer/com.apple.e5rt.e5bundlecache")),
            Location(
                // ...but the installed .app caches under its *bundle identifier*, so the
                // entry above only ever matched dev builds: a shipped user's compiled ANE
                // bytecode (269 MB measured) was neither counted by `breakdown()` nor
                // removed by `deleteAll()`. Both are listed because either binary can be
                // the one that populated a cache; empty locations are hidden anyway.
                name: "Compiled model cache (installed app)",
                url: home.appendingPathComponent(
                    "Library/Caches/\(Bundle.main.bundleIdentifier ?? "com.openwhisperer.app")/com.apple.e5rt.e5bundlecache")),
        ]
    }

    /// WhisperKit's own download folder, which the app used until 1.10 and other apps still may.
    static var sharedWhisperHub: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/huggingface")
    }

    private static let whisperMove = DispatchGroup()

    /// One-time move of this app's Whisper model out of ~/Documents, which iCloud may sync, into
    /// the app's own folder, so it isn't downloaded again. In the background: on another volume
    /// it is a 1.5 GB copy. Only after an earlier version was set up, so a new install never looks
    /// into ~/Documents.
    static func migrateWhisperHubIfNeeded() {
        let old = sharedWhisperHub, new = Paths.whisperHubFolder
        guard FileManager.default.fileExists(atPath: Paths.setupComplete.path), WhisperHub.canMove(from: old, to: new) else { return }
        whisperMove.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            defer { whisperMove.leave() }
            do {
                try WhisperHub.move(from: old, to: new)
                NSLog("ModelStorage: moved the Whisper model to \(new.path)")
            } catch {
                // Non-fatal: what was not moved stays, and WhisperKit downloads it again.
                NSLog("ModelStorage: moving the Whisper model failed: \(error.localizedDescription)")
            }
        }
    }

    /// Returns once a move that is under way has ended; at once when there is none.
    static func waitForWhisperMove() { whisperMove.wait() }

    /// Recursive on-disk (allocated) size of a file or directory; 0 when missing.
    static func size(of url: URL) -> Int64 {
        OldVoiceFiles.allocatedSize(of: url)
    }

    static func format(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: bytes)
    }

    /// Per-location breakdown (non-empty only) + the grand total, for the confirm dialog.
    static func breakdown() -> (lines: [String], total: Int64) {
        let sizes = [
            ("Whisper STT model", WhisperHub.size(in: Paths.whisperHubFolder)),
            ("Whisper STT model in Documents/huggingface, where other apps may use it too", WhisperHub.size(in: sharedWhisperHub)),
        ] + locations.map { ($0.name, size(of: $0.url)) }
        let lines = sizes.filter { $0.1 > 0 }.map { "•  \($0.0) — \(format($0.1))" }
        return (lines, sizes.reduce(0) { $0 + $1.1 })
    }

    /// Human-readable confirmation body: what gets removed + how much space it frees.
    static func confirmationMessage() -> String {
        let (lines, total) = breakdown()
        guard total > 0 else { return "No downloaded models were found — nothing to delete." }
        return OldVoiceFiles.deleteModelsMessage(lines: lines, freed: format(total), removedEngines: removedEnginesOnDisk())
    }

    /// The reverted Parakeet engine's models (FluidAudio's, in Application Support).
    static var parakeetFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/FluidAudio/Models")
    }

    /// The removed engines whose files are still on disk, as the confirmation names them.
    static func removedEnginesOnDisk() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let models = OldVoiceFiles.modelsFolder(home: home)
        let kokoro = size(of: models.appendingPathComponent("kokoro-82m-coreml")) + size(of: models.appendingPathComponent("kokoro"))
        return [("Kokoro", kokoro), ("Supertonic-3", size(of: models.appendingPathComponent("supertonic-3"))),
                ("Parakeet", size(of: parakeetFolder))]
            .filter { $0.1 > 0 }.map(\.0)
    }

    /// Best-effort wipe of every location. Missing paths are ignored.
    static func deleteAll() {
        let fm = FileManager.default
        for hub in [Paths.whisperHubFolder, sharedWhisperHub] { WhisperHub.delete(in: hub) }
        for loc in locations { try? fm.removeItem(at: loc.url) }
        // The removed engines' folders are gone by now; this also takes FluidAudio's parent
        // folders, but only if that left them empty (another app's models keep them).
        OldVoiceFiles.remove(home: fm.homeDirectoryForCurrentUser)
    }
}
