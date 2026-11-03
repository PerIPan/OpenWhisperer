import Foundation

/// On-disk locations of everything OpenWhisperer downloads or compiles, with helpers to
/// total their size and wipe them — backing the "Delete models" maintenance button in
/// Server & Logs. Removing these forces a clean re-download + Neural-Engine recompile on
/// next use (the same reset that fixes a wedged/corrupt model cache).
enum ModelStorage {
    struct Location {
        let name: String
        let url: URL
    }

    /// Where the removed Kokoro and Supertonic-3 engines (owner, 3 Nov 2026) kept their models,
    /// voices and lexicon: FluidAudio's cache. Nothing reads it any more. It is **not** deleted
    /// automatically — it is the user's disk, and a silent delete of a few hundred MB is not ours
    /// to make — but it stays listed below, so Settings → Advanced → "Delete models" (which shows
    /// what it removes and asks first) reclaims it, and Diagnostics says it is there and how to
    /// remove it. Same treatment the Parakeet orphan got in 2026-07.
    static var removedEngines: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/fluidaudio")
    }

    /// The caches OpenWhisperer populates: the Whisper STT model (WhisperKit's HF hub
    /// under Application Support), Pocket TTS's models and voices, and the compiled
    /// CoreML/ANE bytecode. The Kokoro/Supertonic-3 and Parakeet paths are orphans of
    /// removed engines and the Documents path a legacy Whisper location — all listed so
    /// "Delete models" reclaims them; empty locations are hidden from the breakdown.
    static var locations: [Location] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            Location(
                // The hub root, not just .../argmaxinc/whisperkit-coreml — the
                // tokenizer lives beside it under .../openai/whisper-large-v3 and was
                // otherwise neither counted nor reclaimed.
                name: "Whisper STT model",
                url: Paths.whisperHubBase),
            Location(
                // The models (English, and any of the six other languages used) and any stock
                // voices fetched; Heart and the program are in the app.
                name: "Pocket TTS models",
                url: Paths.pocketFolder),
            Location(
                name: "Kokoro and Supertonic-3 models (removed engines)",
                url: removedEngines),
            Location(
                name: "Whisper STT model (legacy location)",
                url: home.appendingPathComponent("Documents/huggingface/models/argmaxinc/whisperkit-coreml")),
            Location(
                name: "Parakeet STT models (removed engine)",
                url: home.appendingPathComponent("Library/Application Support/FluidAudio/Models")),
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

    /// One-time move of the Whisper (WhisperKit) hub from its legacy ~/Documents/huggingface
    /// location into the app's Application Support space — so a 1.5 GB model isn't dumped in
    /// the user's (often iCloud-synced) Documents, and everything the app downloads sits under
    /// one removable folder. A same-volume move is an instant rename (no 1.5 GB copy); skipped
    /// when the new location already exists. Call at launch BEFORE the model is loaded.
    static func migrateWhisperHubIfNeeded() {
        let fm = FileManager.default
        let old = fm.homeDirectoryForCurrentUser.appendingPathComponent("Documents/huggingface")
        let new = Paths.whisperHubBase
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
        do {
            try fm.createDirectory(at: Paths.modelsDir, withIntermediateDirectories: true)
            try fm.moveItem(at: old, to: new)
            NSLog("ModelStorage: migrated Whisper hub → \(new.path)")
        } catch {
            // Non-fatal: leave the legacy cache; WhisperKit re-downloads to the new path.
            NSLog("ModelStorage: Whisper hub migration failed (\(error.localizedDescription)); leaving legacy cache")
        }
    }

    /// Recursive on-disk (allocated) size of a file or directory; 0 when missing.
    static func size(of url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        let key: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        if !isDir.boolValue {
            return Int64((try? url.resourceValues(forKeys: key))?.totalFileAllocatedSize ?? 0)
        }
        var total: Int64 = 0
        if let en = fm.enumerator(at: url, includingPropertiesForKeys: Array(key)) {
            for case let f as URL in en {
                total += Int64((try? f.resourceValues(forKeys: key))?.totalFileAllocatedSize ?? 0)
            }
        }
        return total
    }

    static func format(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: bytes)
    }

    /// Per-location breakdown (non-empty only) + the grand total, for the confirm dialog.
    static func breakdown() -> (lines: [String], total: Int64) {
        var lines: [String] = []
        var total: Int64 = 0
        for loc in locations {
            let s = size(of: loc.url)
            total += s
            if s > 0 { lines.append("•  \(loc.name) — \(format(s))") }
        }
        return (lines, total)
    }

    /// Human-readable confirmation body: what gets removed + how much space it frees.
    static func confirmationMessage() -> String {
        let (lines, total) = breakdown()
        guard total > 0 else { return "No downloaded models were found — nothing to delete." }
        return "Frees \(format(total)):\n\n" + lines.joined(separator: "\n")
            + "\n\nThe models re-download automatically the next time you dictate or use speech."
    }

    /// Best-effort wipe of every location. Missing paths are ignored.
    static func deleteAll() {
        let fm = FileManager.default
        for loc in locations { try? fm.removeItem(at: loc.url) }
    }
}
