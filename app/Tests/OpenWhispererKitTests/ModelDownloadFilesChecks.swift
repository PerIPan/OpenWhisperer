import Foundation
import OpenWhispererKit

/// The unfinished files of a speech model's download, in a folder laid out as WhisperKit does it.
func modelDownloadFilesFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("ModelDownloadFiles: \(label)") }
    }
    let unfinished = "models/argmaxinc/whisperkit-coreml/.cache/huggingface/download/openai_whisper-large-v3_947MB"
    let weights = "AudioEncoder.mlmodelc/weights/weight.bin", hash = String(repeating: "ab", count: 32)
    withTemporaryFolder { hub in
        func add(_ path: String, bytes: Int) throws -> URL {
            let file = hub.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 7, count: bytes).write(to: file)
            return file
        }
        func size(_ file: URL) -> Int? { (try? Data(contentsOf: file))?.count }
        let files = ModelDownloadFiles(of: .translating, in: hub), other = ModelDownloadFiles(of: .fast, in: hub)
        check("nothing is written where nothing is", !files.areBeingWritten)

        // Whether somebody still writes: the next download goes on in the same file.
        let begun = try add("\(unfinished)/\(weights).\(hash).incomplete", bytes: 100)
        let note = try add("\(unfinished)/config.json.metadata", bytes: 10)
        check("a file that lies there is not being written", !files.areBeingWritten)
        let reader = try FileHandle(forReadingFrom: note)
        check("another file of the folder does not count", !files.areBeingWritten)
        let writer = try FileHandle(forWritingTo: begun)
        check("an open unfinished file is being written", files.areBeingWritten)
        check("one model's download is not the other's", !other.areBeingWritten)
        files.makeResumable()
        check("a file that is being written is not cut", size(begun) == 100)
        try writer.close()
        check("closed, it is over", !files.areBeingWritten)
        try reader.close()

        // A file left at its full size is refused at every try. One byte less, and it can go on.
        let empty = try add("\(unfinished)/config.json.\(hash).incomplete", bytes: 0)
        let whole = try add("models/argmaxinc/whisperkit-coreml/openai_whisper-large-v3_947MB/\(weights)", bytes: 50)
        let others = try add("\(unfinished)/../openai_whisper-large-v3-v20240930_turbo/\(weights).\(hash).incomplete", bytes: 30)
        files.makeResumable()
        check("an unfinished file loses its last byte and nothing else", (try? Data(contentsOf: begun)) == Data(repeating: 7, count: 99))
        check("an empty one stays as it is", size(empty) == 0)
        check("finished files, notes and the other model's files are not touched",
              size(whole) == 50 && size(note) == 10 && size(others) == 30)
    }

    // The bytes that are here, for the percent: finished files, unfinished ones, and nothing twice.
    withTemporaryFolder { hub in
        func add(_ path: String, bytes: Int) throws {
            let file = hub.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 7, count: bytes).write(to: file)
        }
        let model = "models/argmaxinc/whisperkit-coreml/openai_whisper-large-v3_947MB"
        let files = ModelDownloadFiles(of: .translating, in: hub)
        func here(_ label: String, _ want: Int) {
            check("\(label): \(files.bytesHere) bytes here, expected \(want)", files.bytesHere == want)
        }
        here("no folder", 0)
        try add("\(model)/config.json", bytes: 11)
        try add("\(model)/AudioEncoder.mlmodelc/model.mil", bytes: 200)
        here("finished files", 211)
        try add("\(unfinished)/\(weights).\(hash).incomplete", bytes: 3000)
        here("and an unfinished one", 3211)
        try add("\(unfinished)/config.json.metadata", bytes: 40_000)
        try add("\(unfinished)/../openai_whisper-large-v3-v20240930_turbo/\(weights).\(hash).incomplete", bytes: 50_000)
        try add("\(model)/../openai_whisper-large-v3-v20240930_turbo/config.json", bytes: 60_000)
        here("notes and the other model do not count", 3211)
        try add("\(model)/\(weights)", bytes: 3000)
        here("a file seen in both places, while it is moved, counts once", 3211)
        try add("\(unfinished)/TextDecoder.mlmodelc/weights/weight.bin.\(hash).incomplete", bytes: 500)
        here("the same name in another part is another file", 3711)
    }
    return failures
}
