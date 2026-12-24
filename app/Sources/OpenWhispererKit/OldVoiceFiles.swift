import Foundation

/// The files the removed Kokoro and Supertonic-3 engines left on disk (owner, 3 Nov 2026: Pocket
/// TTS is the only engine). They sit in three folders inside FluidAudio's shared TTS cache,
/// `~/.cache/fluidaudio/Models`: Kokoro's voices (`kokoro-82m-coreml`), its lexicon and G2P model
/// (`kokoro`), and Supertonic-3 (`supertonic-3`). Nothing reads them any more.
///
/// Only these three, never the whole cache: FluidAudio keeps every app's TTS models there (its own
/// Pocket TTS port, StyleTTS2 and others), and those are not ours to remove. And never on their own:
/// it is the user's disk, so they stay until the user removes them in Settings → Advanced ("Remove
/// old voice files…", which lists them and asks first) or with "Delete models".
///
/// Pure Foundation so it is tested on a throwaway folder (`OldVoiceFilesChecks`).
public enum OldVoiceFiles {
    public struct Folder: Sendable, Equatable {
        /// How Settings and Delete models name it.
        public let name: String
        public let url: URL
    }

    /// FluidAudio's shared TTS model folder.
    public static func modelsFolder(home: URL) -> URL {
        home.appendingPathComponent(".cache/fluidaudio/Models")
    }

    /// The three folders the removed engines made, whether or not they exist.
    public static func folders(home: URL) -> [Folder] {
        let models = modelsFolder(home: home)
        return [
            Folder(name: "Kokoro voices (removed engine)", url: models.appendingPathComponent("kokoro-82m-coreml")),
            Folder(name: "Kokoro lexicon (removed engine)", url: models.appendingPathComponent("kokoro")),
            Folder(name: "Supertonic-3 model (removed engine)", url: models.appendingPathComponent("supertonic-3")),
        ]
    }

    /// Bytes on disk (allocated) the three folders still take; 0 when they are gone.
    public static func size(home: URL) -> Int64 {
        folders(home: home).reduce(0) { $0 + allocatedSize(of: $1.url) }
    }

    /// Removes the three folders, then FluidAudio's `Models` and `fluidaudio` folders above them —
    /// each only if that left it empty. Missing paths are ignored.
    public static func remove(home: URL) {
        let fm = FileManager.default
        for folder in folders(home: home) { try? fm.removeItem(at: folder.url) }
        let models = modelsFolder(home: home)
        for dir in [models, models.deletingLastPathComponent()] {
            if let left = try? fm.contentsOfDirectory(atPath: dir.path), left.isEmpty {
                try? fm.removeItem(at: dir)
            }
        }
    }

    /// Settings → Advanced → Delete models' confirmation: what goes and what it frees, what comes
    /// back, and — when a removed engine's files are among them (`removedEngines`, as named there:
    /// "Kokoro", "Supertonic-3", "Parakeet") — that those never come back and may be shared with
    /// another app that uses FluidAudio, as "Remove old voice files" says.
    public static func deleteModelsMessage(lines: [String], freed: String, removedEngines: [String]) -> String {
        var text = "Frees \(freed):\n\n" + lines.joined(separator: "\n")
            + "\n\nThe selected voice downloads again right away, or when the server starts if it is stopped."
            + " Whisper downloads again the next time Open Whisperer starts."
        if let last = removedEngines.last {
            let names = removedEngines.count == 1 ? last : removedEngines.dropLast().joined(separator: ", ") + " and " + last
            text += " \(names) files are removed for good and never downloaded again."
                + " Another app that uses FluidAudio may share those folders; it would download its own copy again."
        }
        return text
    }

    /// Recursive allocated size of a file or folder; 0 when missing. Also what `ModelStorage`
    /// (app) measures every model folder with.
    public static func allocatedSize(of url: URL) -> Int64 {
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
}
