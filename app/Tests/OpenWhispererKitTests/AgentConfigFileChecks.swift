import Foundation
import OpenWhispererKit

/// Run `body` with an empty folder that is deleted afterwards. A throw ends the run.
func withTemporaryFolder(_ body: (URL) throws -> Void) {
    let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        .appendingPathComponent("owkit-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try body(folder)
    } catch {
        fatalError("a check on a temporary folder stopped: \(error)")
    }
}

func fileMode(_ url: URL) -> Int? {
    ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? NSNumber)?.intValue
}

func isSymlink(_ url: URL) -> Bool {
    (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
}

/// Checks for `AgentConfigFile`, the one way the app writes a file it shares with an agent.
func agentConfigFileFailures() -> [String] {
    var failures: [String] = []
    func expect(_ cond: Bool, _ name: String) { if !cond { failures.append("AgentConfigFile.\(name)") } }
    let fm = FileManager.default

    withTemporaryFolder { folder in
        func text(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }

        // New file, in a folder that does not exist yet, with the mode asked for.
        let new = folder.appendingPathComponent("a/b/.claude.json")
        expect(try AgentConfigFile.read(new) == nil, "absentReadsAsNil")
        try AgentConfigFile.write(Data("1".utf8), to: new, newFileMode: 0o600)
        expect(text(new) == "1" && fileMode(new) == 0o600, "newFileMode")

        // The mode of an existing file stays, whatever a new one would get.
        let settings = folder.appendingPathComponent("settings.json")
        try Data("old".utf8).write(to: settings)
        try fm.setAttributes([.posixPermissions: 0o640], ofItemAtPath: settings.path)
        try AgentConfigFile.write(Data("new".utf8), to: settings)
        expect(text(settings) == "new" && fileMode(settings) == 0o640, "keepsMode")

        // A symlink stays one, through a chain and a relative step, and the file it leads to is
        // the one that changes.
        let dotfiles = folder.appendingPathComponent("dotfiles")
        try fm.createDirectory(at: dotfiles, withIntermediateDirectories: true)
        let target = dotfiles.appendingPathComponent("settings.json")
        try Data("old".utf8).write(to: target)
        let middle = dotfiles.appendingPathComponent("middle"), link = folder.appendingPathComponent("link.json")
        try fm.createSymbolicLink(atPath: middle.path, withDestinationPath: "settings.json")
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: middle.path)
        try AgentConfigFile.write(Data("new".utf8), to: link)
        expect(isSymlink(link) && isSymlink(middle), "keepsSymlinks")
        expect(text(target) == "new", "writesSymlinkTarget")
        // A link whose file does not exist yet: the file is made, the link stays.
        let dangling = folder.appendingPathComponent("dangling.json")
        try fm.createSymbolicLink(atPath: dangling.path, withDestinationPath: "dotfiles/later.json")
        try AgentConfigFile.write(Data("x".utf8), to: dangling)
        expect(isSymlink(dangling) && text(dotfiles.appendingPathComponent("later.json")) == "x", "fillsDanglingSymlink")

        // A file that can't be read is an error, never an empty one, and is not written over.
        let locked = folder.appendingPathComponent("config.toml")
        try Data("secret".utf8).write(to: locked)
        try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        expect((try? AgentConfigFile.read(locked)) == nil, "unreadableThrows")
        expect((try? AgentConfigFile.write(Data("x".utf8), to: locked)) == nil, "unreadableNotWritten")
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: locked.path)
        expect(text(locked) == "secret", "unreadableKept")
        expect((try? AgentConfigFile.write(Data("x".utf8), to: locked)) == nil && text(locked) == "secret", "readOnlyRefused")

        // The same content writes nothing, and no temporary file is left anywhere.
        let inode = try fm.attributesOfItem(atPath: settings.path)[.systemFileNumber] as? Int
        try AgentConfigFile.write(Data("new".utf8), to: settings)
        expect(try fm.attributesOfItem(atPath: settings.path)[.systemFileNumber] as? Int == inode, "sameContentNotRewritten")
        let left = fm.enumerator(atPath: folder.path)?.compactMap { $0 as? String }.filter { $0.contains(".openwhisperer-") } ?? []
        expect(left.isEmpty, "leavesNoTemporaryFile \(left)")
    }
    return failures
}
