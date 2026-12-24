import Foundation

/// The command line an agent runs for our hook: how it is written, and how one of ours (from any
/// version) is told apart from someone else's.
public enum HookCommand {
    /// For Claude Code and Codex, which hand the line to a shell. Quoted for a folder with a space
    /// in its name; does nothing when the app was deleted, instead of failing on every prompt.
    public static func guarded(_ script: String) -> String {
        "test ! -x \(quoted(script)) || \(quoted(script))"
    }

    /// For Antigravity, which expects a JSON object back even when there is nothing to say. It
    /// brings its own shell: how Antigravity starts a command is not documented.
    public static func guardedAnsweringJSON(_ script: String) -> String {
        "/bin/sh -c 'test -x \"$0\" && exec \"$0\"; echo \"{}\"' \(quoted(script))"
    }

    static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The script files the app has ever registered, inside an app bundle's `Resources/hooks` or,
    /// added by hand from the old README, in the `hooks` folder of a checkout of this project.
    /// The file name alone is not enough: `~/.claude/hooks/tts-hook.sh` may be the user's own.
    private static let scriptNames = ["voice-context", "agy-previnvocation", "tts-hook", "codex-tts-hook"]
    private static let ownScript = try! NSRegularExpression(
        pattern: #"(?:/Contents/Resources|(?:open[ -]?whisperer|claude[ -]?whisperer|mlx-openai-whisper)[^/]*)"#
            + #"/hooks/(?:"# + scriptNames.joined(separator: "|") + #")\.sh(?=$|['"\\\s;|&)])"#,
        options: [.caseInsensitive])

    public static func isOwn(_ command: String) -> Bool {
        ownScript.firstMatch(in: command, range: NSRange(command.startIndex..., in: command)) != nil
    }

    /// The script one of our commands runs, as the shell would read it. `nil` when it can't be
    /// told: not ours, a path that needs a variable other than `$HOME`, or a relative one.
    public static func script(in command: String, home: String) -> String? {
        guard isOwn(command), let word = scriptWord(in: command) else { return nil }
        // A quoted word is a path with a space in it, or a whole command line (`bash -c 'X=1 /…'`).
        if let inner = scriptWord(in: word), inner != word, word.hasSuffix(inner) {
            let path = resolved(inner, home: home)
            if path.hasPrefix("/") { return path.contains("$") ? nil : path }
        }
        let path = resolved(word, home: home)
        // Relative: only what a shell leaves of the unquoted path with a space that 2.1.1 stored is
        // known to be wrong. Any other (`cd … && ./hooks/…`) may well work.
        let isCutPath = command.hasPrefix("/") && !path.contains(where: \.isWhitespace)
        return path.contains("$") || !(path.hasPrefix("/") || isCutPath) ? nil : path
    }

    private static func scriptWord(in command: String) -> String? {
        words(command).last { word in scriptNames.contains { word.hasSuffix("/hooks/\($0).sh") } }
    }

    private static func resolved(_ path: String, home: String) -> String {
        for prefix in ["~", "$HOME", "${HOME}"] where path.hasPrefix(prefix + "/") {
            return home + path.dropFirst(prefix.count)
        }
        return path
    }

    /// The command's words, with quotes and backslashes resolved.
    private static func words(_ command: String) -> [String] {
        var words: [String] = [], word = "", quote: Character?, escaped = false
        for c in command {
            if escaped {
                word.append(c)
                escaped = false
            } else if let q = quote {
                if c == q { quote = nil } else if c == "\\", q == "\"" { escaped = true } else { word.append(c) }
            } else if c == "\\" {
                escaped = true
            } else if c == "'" || c == "\"" {
                quote = c
            } else if c.isWhitespace || ";|&()".contains(c) {
                words.append(word)
                word = ""
            } else {
                word.append(c)
            }
        }
        words.append(word)
        return words
    }

    /// Why the hook can't be registered from where the app is running now, or `nil` when it can.
    /// macOS runs a freshly downloaded app from a temporary copy, and a disk image goes away: a
    /// hook pointing into either would stop working.
    public static func placeProblem(bundlePath: String, volumeIsReadOnly: Bool, scriptExists: Bool) -> String? {
        if bundlePath.contains("/AppTranslocation/") || volumeIsReadOnly {
            return "Open Whisperer is running from a disk image or a temporary folder. Move it to the Applications folder, open it from there, then connect again."
        }
        if !scriptExists {
            return "This copy of Open Whisperer is incomplete: its hook file is missing. Install the app again, then connect."
        }
        return nil
    }
}
