import Foundation

/// The speech model's files inside a WhisperKit download folder. Until 1.10 the app used
/// WhisperKit's own shared place, `~/Documents/huggingface`, where other apps keep models too, so
/// only what this app put there may be moved or deleted: its checkpoints and their tokenizer.
public enum WhisperHub {
    /// Every checkpoint this app has ever downloaded.
    static let checkpoints = STTModelChoice.allCases.map(\.modelName)
    static let modelsPath = "models/argmaxinc/whisperkit-coreml"
    static let tokenizerPath = "models/openai/whisper-large-v3"
    /// Where the download keeps its unfinished files.
    static func unfinishedPath(_ checkpoint: String) -> String { "\(modelsPath)/.cache/huggingface/download/\(checkpoint)" }

    /// What is ours in `hub`, as paths under it; only what exists. Without one of our checkpoints
    /// nothing is: the tokenizer may be another app's. With another app's checkpoint beside ours
    /// the tokenizer is left out, because that app may read it too.
    static func ownPaths(in hub: URL) -> [String] {
        let fm = FileManager.default
        func exists(_ path: String) -> Bool { fm.fileExists(atPath: hub.appendingPathComponent(path).path) }
        let models = hub.appendingPathComponent(modelsPath)
        let present = ((try? fm.contentsOfDirectory(atPath: models.path)) ?? []).filter { name in
            var isFolder: ObjCBool = false
            return !name.hasPrefix(".")
                && fm.fileExists(atPath: models.appendingPathComponent(name).path, isDirectory: &isFolder) && isFolder.boolValue
        }
        let ours = checkpoints.filter { present.contains($0) || exists(unfinishedPath($0)) }
        if ours.isEmpty { return [] }
        if present.contains(where: { !checkpoints.contains($0) }) {
            return ours.flatMap { ["\(modelsPath)/\($0)", unfinishedPath($0)] }.filter(exists)
        }
        return [modelsPath, tokenizerPath].filter(exists)
    }

    /// Bytes on disk our files in `hub` take.
    public static func size(in hub: URL) -> Int64 {
        ownPaths(in: hub).reduce(0) { $0 + OldVoiceFiles.allocatedSize(of: hub.appendingPathComponent($1)) }
    }

    /// Delete our files from `hub`, then the folders above them that are empty now.
    public static func delete(in hub: URL) {
        let paths = ownPaths(in: hub)
        for path in paths { try? FileManager.default.removeItem(at: hub.appendingPathComponent(path)) }
        removeEmptyFolders(above: paths, in: hub)
    }

    /// Whether one of our checkpoints is in `old` while `new` has no speech model yet.
    public static func canMove(from old: URL, to new: URL) -> Bool {
        let fm = FileManager.default
        return !fm.fileExists(atPath: new.appendingPathComponent(modelsPath).path)
            && checkpoints.contains { fm.fileExists(atPath: old.appendingPathComponent("\(modelsPath)/\($0)").path) }
    }

    /// Move our files from `old` to `new`; everything else in `old` stays where it is.
    public static func move(from old: URL, to new: URL) throws {
        let fm = FileManager.default
        let paths = ownPaths(in: old)
        for path in paths {
            let target = new.appendingPathComponent(path)
            if fm.fileExists(atPath: target.path) { continue }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: old.appendingPathComponent(path), to: target)
        }
        let tokenizer = new.appendingPathComponent(tokenizerPath)
        if !paths.contains(tokenizerPath), !fm.fileExists(atPath: tokenizer.path) {
            try fm.createDirectory(at: tokenizer.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.copyItem(at: old.appendingPathComponent(tokenizerPath), to: tokenizer)
        }
        removeEmptyFolders(above: paths, in: old)
    }

    private static func removeEmptyFolders(above paths: [String], in hub: URL) {
        let fm = FileManager.default
        for path in paths {
            var folder = hub.appendingPathComponent(path).deletingLastPathComponent()
            while folder.path.hasPrefix(hub.path), (try? fm.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
                try? fm.removeItem(at: folder)
                folder.deleteLastPathComponent()
            }
        }
    }
}
