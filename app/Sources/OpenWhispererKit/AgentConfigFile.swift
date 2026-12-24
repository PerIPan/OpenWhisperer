import Foundation

/// Reading and writing the config files the app shares with the coding agents and with the
/// user's other tools: `~/.claude/settings.json`, `~/.claude.json`, `~/.codex/config.toml`,
/// `~/.codex/hooks.json` and Antigravity's two. Every write to one of them goes through here.
public enum AgentConfigFile {
    public enum Problem: Error, Equatable {
        /// The file is there, but its content can't be read.
        case unreadable
        case notWritable(String)
    }

    /// The file's content, or `nil` when there is no file. A file that exists and can't be read
    /// throws: treating it as empty would write our entries over all of it.
    public static func read(_ url: URL) throws -> Data? {
        let target = resolvingLinks(url)
        var info = stat()
        guard lstat(target.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw Problem.unreadable
        }
        guard let data = try? Data(contentsOf: target) else { throw Problem.unreadable }
        return data
    }

    /// Replace the file's content in one step. A symlink stays a symlink (the file it leads to is
    /// written, as dotfiles setups need), an existing file keeps its mode, and a new one gets
    /// `newFileMode`. Nothing is written when the content is already `data`.
    public static func write(_ data: Data, to url: URL, newFileMode: mode_t = 0o644) throws {
        let target = resolvingLinks(url)
        let existing = try read(target)
        if existing == data { return }
        var mode = newFileMode
        if existing != nil {
            var info = stat()
            // A rename needs only the folder's permission, so a read-only file is refused here.
            guard stat(target.path, &info) == 0, access(target.path, W_OK) == 0 else {
                throw Problem.notWritable("the file is read-only")
            }
            mode = info.st_mode & 0o7777
        }
        let folder = target.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw Problem.notWritable(error.localizedDescription)
        }
        let temp = folder.appendingPathComponent(".\(target.lastPathComponent).openwhisperer-\(UUID().uuidString)")
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw Problem.notWritable(String(cString: strerror(errno))) }
        defer { close(fd) }
        do {
            try FileHandle(fileDescriptor: fd, closeOnDealloc: false).write(contentsOf: data)
            guard fchmod(fd, mode) == 0, fsync(fd) == 0, rename(temp.path, target.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } catch {
            unlink(temp.path)
            throw Problem.notWritable(error.localizedDescription)
        }
    }

    /// The file `url` leads to, link by link. Done by hand because `resolvingSymlinksInPath()`
    /// leaves a link whose target does not exist yet as it is, and the write would replace it.
    static func resolvingLinks(_ url: URL) -> URL {
        var current = url
        for _ in 0..<32 {
            guard let next = try? FileManager.default.destinationOfSymbolicLink(atPath: current.path) else { break }
            current = next.hasPrefix("/")
                ? URL(fileURLWithPath: next)
                : current.deletingLastPathComponent().appendingPathComponent(next).standardizedFileURL
        }
        return current
    }
}
