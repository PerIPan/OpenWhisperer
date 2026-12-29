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
        try writer.close()
        check("closed, it is over", !files.areBeingWritten)
        try reader.close()
    }
    return failures
}
