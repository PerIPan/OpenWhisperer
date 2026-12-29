import Foundation

/// The files of one speech model, as WhisperKit's downloader leaves them. Those it has begun and not
/// finished stand beside the model's folder and are moved into it one by one, each when it is whole.
public struct ModelDownloadFiles: Sendable {
    private let folder: URL
    private let unfinishedFolder: URL

    /// - Parameter hub: the folder WhisperKit downloads into (its `downloadBase`).
    public init(of model: STTModelChoice, in hub: URL) {
        folder = hub.appendingPathComponent("\(WhisperHub.modelsPath)/\(model.modelName)")
        unfinishedFolder = hub.appendingPathComponent(WhisperHub.unfinishedPath(model.modelName))
    }

    private var unfinished: [URL] {
        ((try? FileManager.default.subpathsOfDirectory(atPath: unfinishedFolder.path)) ?? [])
            .filter { $0.hasSuffix(".incomplete") }
            .map { unfinishedFolder.appendingPathComponent($0) }
    }

    /// Bytes of the model on this Mac, in finished files and in unfinished ones.
    public var bytesHere: Int {
        func sizes(in folder: URL) -> [String: Int] {
            let paths = (try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []
            return paths.reduce(into: [:]) { sizes, path in
                var status = stat()
                if stat(folder.appendingPathComponent(path).path, &status) == 0, status.st_mode & S_IFMT == S_IFREG {
                    sizes[path] = Int(status.st_size)
                }
            }
        }
        // Each file once, by its path in the model: an unfinished one is called that, a dot, the
        // file's hash and ".incomplete". The unfinished ones first: a file that is moved meanwhile is
        // then seen at one place or at both, never at none.
        var here: [String: Int] = [:]
        for (path, size) in sizes(in: unfinishedFolder) where path.hasSuffix(".incomplete") {
            let name = ((path as NSString).deletingPathExtension as NSString).deletingPathExtension
            here[name] = max(size, here[name] ?? 0)
        }
        return here.merging(sizes(in: folder), uniquingKeysWith: max).values.reduce(0, +)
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

    /// Cut one byte off every unfinished file, so that the next download can go on with all of them.
    ///
    /// A download that ends between a file's last byte and its move into the model's folder leaves
    /// that file at its full size. The next one then asks for what comes behind the end, Hugging Face
    /// refuses (416), and no later try gets past it. With a byte missing it asks for that byte. Any
    /// other unfinished file fetches one byte twice.
    ///
    /// Does nothing while one of them is being written: the writer goes on from where it was, and the
    /// byte cut off before it would stay a hole in the finished file, which nothing looks for.
    public func makeResumable() {
        if areBeingWritten { return }
        for file in unfinished {
            var status = stat()
            if stat(file.path, &status) == 0, status.st_size > 0 { truncate(file.path, status.st_size - 1) }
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
