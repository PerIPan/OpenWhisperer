import Foundation

/// The files of one speech model that WhisperKit's downloader has begun and not finished. They stand
/// beside the model's folder and are moved into it one by one, each when it is whole.
public struct ModelDownloadFiles: Sendable {
    private let unfinishedFolder: URL

    /// - Parameter hub: the folder WhisperKit downloads into (its `downloadBase`).
    public init(of model: STTModelChoice, in hub: URL) {
        unfinishedFolder = hub.appendingPathComponent(WhisperHub.unfinishedPath(model.modelName))
    }

    private var unfinished: [URL] {
        ((try? FileManager.default.subpathsOfDirectory(atPath: unfinishedFolder.path)) ?? [])
            .filter { $0.hasSuffix(".incomplete") }
            .map { unfinishedFolder.appendingPathComponent($0) }
    }

    /// Whether this process still writes into one of them. WhisperKit writes from a task of its own,
    /// which a cancelled download does not wait for; the open file is the only sign of it.
    public var areBeingWritten: Bool {
        let files = Set(unfinished.compactMap { file in
            var status = stat()
            return stat(file.path, &status) == 0 ? FileIdentity(status) : nil
        })
        if files.isEmpty { return false }
        // What this process has open, by number.
        let open = ((try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd")) ?? []).compactMap(Int32.init)
        return open.contains { number in
            var status = stat()
            return fstat(number, &status) == 0 && files.contains(FileIdentity(status))
        }
    }
}

/// Which file it is, whatever its path is called.
private struct FileIdentity: Hashable {
    let device: dev_t
    let number: ino_t

    init(_ status: stat) {
        device = status.st_dev
        number = status.st_ino
    }
}
