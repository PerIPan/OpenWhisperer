import Foundation
import OpenWhispererKit

/// Checks for `WhisperHub`: moving and deleting the speech model takes this app's files only, out
/// of a folder other apps keep models in.
func whisperHubFailures() -> [String] {
    var failures: [String] = []
    let ours = "models/argmaxinc/whisperkit-coreml/openai_whisper-large-v3-v20240930_turbo/a.bin"
    let ourSecond = "models/argmaxinc/whisperkit-coreml/openai_whisper-large-v3_947MB/a.bin"
    let ourMetadata = "models/argmaxinc/whisperkit-coreml/.cache/huggingface/download/openai_whisper-large-v3-v20240930_turbo/a.metadata"
    let tokenizer = "models/openai/whisper-large-v3/tokenizer.json"
    let otherVariant = "models/argmaxinc/whisperkit-coreml/openai_whisper-small/a.bin"
    let otherModel = "models/mlx-community/llama/a.bin"

    func hub(_ folder: URL, _ name: String, _ paths: [String]) throws -> URL {
        let hub = folder.appendingPathComponent(name)
        for path in paths {
            let file = hub.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(path.utf8).write(to: file)
        }
        return hub
    }
    func contents(_ hub: URL) -> Set<String> {
        let all = FileManager.default.enumerator(atPath: hub.path)?.compactMap { $0 as? String } ?? []
        return Set(all.filter { (try? Data(contentsOf: hub.appendingPathComponent($0))) != nil })
    }

    let cases: [(name: String, before: [String], moved: [String], left: [String])] = [
        ("onlyOurs", [ours, ourMetadata, tokenizer], [ours, ourMetadata, tokenizer], []),
        ("besideOtherModels", [ours, ourSecond, tokenizer, otherModel], [ours, ourSecond, tokenizer], [otherModel]),
        // Another WhisperKit app's checkpoint: that app may read the tokenizer too, so it is copied.
        ("besideAnotherCheckpoint", [ours, ourMetadata, tokenizer, otherVariant], [ours, ourMetadata, tokenizer], [tokenizer, otherVariant]),
    ]
    for c in cases {
        withTemporaryFolder { folder in
            let old = try hub(folder, "Documents/huggingface", c.before), new = folder.appendingPathComponent("app/huggingface")
            if !WhisperHub.canMove(from: old, to: new) { failures.append("WhisperHub.\(c.name): not seen as movable") }
            try WhisperHub.move(from: old, to: new)
            if contents(new) != Set(c.moved) { failures.append("WhisperHub.\(c.name): moved \(contents(new).sorted())") }
            if contents(old) != Set(c.left) { failures.append("WhisperHub.\(c.name): left \(contents(old).sorted())") }
            if c.left.isEmpty, FileManager.default.fileExists(atPath: old.path) { failures.append("WhisperHub.\(c.name): empty folder stays") }
            if WhisperHub.canMove(from: old, to: new) { failures.append("WhisperHub.\(c.name): movable twice") }

            // Delete models: 2.1.1 had moved the whole folder, other apps' models included.
            let mixed = try hub(folder, "mixed", c.before)
            WhisperHub.delete(in: mixed)
            if contents(mixed) != Set(c.left) { failures.append("WhisperHub.\(c.name): delete left \(contents(mixed).sorted())") }
            if WhisperHub.size(in: mixed) != 0 { failures.append("WhisperHub.\(c.name): still counts \(WhisperHub.size(in: mixed)) bytes") }
        }
    }
    withTemporaryFolder { folder in
        for (i, theirs) in [[otherVariant, tokenizer, otherModel], [tokenizer, otherModel]].enumerated() {
            let other = try hub(folder, "other\(i)/huggingface", theirs)
            if WhisperHub.canMove(from: other, to: folder.appendingPathComponent("app")) { failures.append("WhisperHub: would take another app's models") }
            WhisperHub.delete(in: other)
            if contents(other) != Set(theirs) { failures.append("WhisperHub: deleted another app's models: \(contents(other).sorted())") }
        }
        let unfinished = try hub(folder, "unfinished", [ourMetadata, otherModel])
        WhisperHub.delete(in: unfinished)
        if contents(unfinished) != [otherModel] { failures.append("WhisperHub: an unfinished download stays: \(contents(unfinished).sorted())") }
        let filled = try hub(folder, "filled", [ours]), old = try hub(folder, "old", [ours])
        if WhisperHub.canMove(from: old, to: filled) { failures.append("WhisperHub: would move over a model that is there") }
    }
    return failures
}
