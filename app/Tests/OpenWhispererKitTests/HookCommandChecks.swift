import Foundation
import OpenWhispererKit

/// Checks for `HookCommand`: the command line registered with an agent, and which commands in a
/// shared hooks file count as ours.
func hookCommandFailures() -> [String] {
    var failures: [String] = []
    func expect(_ cond: Bool, _ name: String, _ detail: String = "") {
        if !cond { failures.append("HookCommand.\(name)" + (detail.isEmpty ? "" : ": \(detail)")) }
    }
    let bundle = "/Applications/OpenWhisperer.app/Contents/Resources/hooks"

    // Every form an earlier version stored, or its README asked to add by hand.
    for own in [
        "\(bundle)/voice-context.sh", "\(bundle)/tts-hook.sh", "\(bundle)/codex-tts-hook.sh", "\(bundle)/agy-previnvocation.sh",
        "/Applications/Claude Whisperer.app/Contents/Resources/hooks/tts-hook.sh",
        "/Applications/ClaudeWhisperer.app/Contents/Resources/hooks/tts-hook.sh",
        "/Users/x/Claude-Whisperer/hooks/tts-hook.sh", "/Users/x/dev/OpenWhisperer/hooks/voice-context.sh",
        "/Users/x/Downloads/OpenWhisperer-main/hooks/voice-context.sh", "bash ~/mlx-openai-whisper/hooks/tts-hook.sh",
        "/Volumes/SSD/My Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh",
        HookCommand.guarded("\(bundle)/voice-context.sh"), HookCommand.guardedAnsweringJSON("\(bundle)/agy-previnvocation.sh"),
    ] {
        expect(HookCommand.isOwn(own), "ownNotRecognised", own)
    }
    // Someone else's, even when it names the app or uses one of our file names.
    for foreign in [
        "echo done | /Applications/OpenWhisperer.app/Contents/Resources/scripts/speak.sh",
        "cd ~/dev/OpenWhisperer && ./scripts/lint-prompt.sh", "terminal-notifier -title 'Open Whisperer' -message hi",
        "/Users/x/.claude/hooks/tts-hook.sh", "/Users/x/.claude/hooks/voice-context.sh",
        "/Users/x/mlx-openai-whisper/h.sh", "\(bundle)/voice-context.sh.bak", "bash '/Users/x/.codex/herdr-agent-state.sh' session",
    ] {
        expect(!HookCommand.isOwn(foreign), "foreignTakenForOurs", foreign)
    }

    // The script a command runs, as a shell reads it.
    let scripts: [(String, String?)] = [
        ("\(bundle)/voice-context.sh", "\(bundle)/voice-context.sh"),
        (HookCommand.guarded("/Users/o'neil/My Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh"),
         "/Users/o'neil/My Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh"),
        (HookCommand.guardedAnsweringJSON("/My Apps/OpenWhisperer.app/Contents/Resources/hooks/agy-previnvocation.sh"),
         "/My Apps/OpenWhisperer.app/Contents/Resources/hooks/agy-previnvocation.sh"),
        // Unquoted, a shell runs only the part up to the space: no such file.
        ("/My Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh", "Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh"),
        ("bash \"$HOME/OpenWhisperer/hooks/voice-context.sh\"", "/Users/x/OpenWhisperer/hooks/voice-context.sh"),
        ("~/OpenWhisperer/hooks/voice-context.sh", "/Users/x/OpenWhisperer/hooks/voice-context.sh"),
        ("$OW_HOME/OpenWhisperer/hooks/voice-context.sh", nil),
        // Wrapped by hand in a command line of its own.
        ("bash -c 'OW_TTS_STYLE=rich \(bundle)/voice-context.sh'", "\(bundle)/voice-context.sh"),
        ("bash -lc \"export OW_TTS_VOICE=pocket:vera; \(bundle)/voice-context.sh\"", "\(bundle)/voice-context.sh"),
        ("sh -c '/usr/bin/env OW_TTS_STYLE=rich \(bundle)/voice-context.sh'", "\(bundle)/voice-context.sh"),
        ("bash -c 'OW_TTS_STYLE=rich $HOME/OpenWhisperer/hooks/voice-context.sh'", "/Users/x/OpenWhisperer/hooks/voice-context.sh"),
        ("bash -c 'OW_TTS_STYLE=rich /My\\ Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh'", nil),
        ("bash '/Users/o'\\''neil/My Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh'",
         "/Users/o'neil/My Apps/OpenWhisperer.app/Contents/Resources/hooks/voice-context.sh"),
        ("cd ~/OpenWhisperer && ./hooks/voice-context.sh", nil),
        ("/usr/local/bin/ding", nil),
    ]
    for (command, want) in scripts {
        let got = HookCommand.script(in: command, home: "/Users/x")
        expect(got == want, "script(in:)", "\(command) -> \(got ?? "nil"), expected \(want ?? "nil")")
    }

    // Run for real, in every shell an agent may hand it to: a folder with a space and a quote, the
    // input passed on, and silence once the app is gone.
    withTemporaryFolder { folder in
        let hooks = folder.appendingPathComponent("o'neil My Apps/OpenWhisperer.app/Contents/Resources/hooks")
        try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true)
        let script = hooks.appendingPathComponent("voice-context.sh")
        let forms: [(name: String, command: String, whenGone: String)] = [
            ("guarded", HookCommand.guarded(script.path), ""),
            ("guardedAnsweringJSON", HookCommand.guardedAnsweringJSON(script.path), "{}\n"),
        ]
        for shell in [["/bin/sh", "-c"], ["/bin/zsh", "-lc"], ["/bin/bash", "-lc"], ["/bin/ksh", "-c"], ["/bin/tcsh", "-c"]] {
            for form in forms {
                try? FileManager.default.removeItem(at: script)
                let gone = try run(shell + [form.command], input: "hi")
                expect(gone.status == 0 && gone.output == form.whenGone, "\(form.name)WhenAppIsGone", "\(shell[0]): \(gone)")
                try Data("#!/bin/bash\nprintf 'got '; cat\n".utf8).write(to: script)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
                let there = try run(shell + [form.command], input: "hi")
                expect(there.status == 0 && there.output == "got hi", "\(form.name)RunsScript", "\(shell[0]): \(there)")
            }
        }
    }

    // Where the app may be connected from.
    expect(HookCommand.placeProblem(bundlePath: "/Applications/OpenWhisperer.app", volumeIsReadOnly: false, scriptExists: true) == nil, "placeApplications")
    expect(HookCommand.placeProblem(bundlePath: "/Volumes/SSD/OpenWhisperer.app", volumeIsReadOnly: false, scriptExists: true) == nil, "placeOtherDisk")
    expect(HookCommand.placeProblem(bundlePath: "/Volumes/OpenWhisperer/OpenWhisperer.app", volumeIsReadOnly: true, scriptExists: true) != nil, "placeDiskImage")
    expect(HookCommand.placeProblem(bundlePath: "/private/var/folders/x/AppTranslocation/1/d/OpenWhisperer.app", volumeIsReadOnly: false, scriptExists: true) != nil, "placeTranslocated")
    expect(HookCommand.placeProblem(bundlePath: "/Applications/OpenWhisperer.app", volumeIsReadOnly: false, scriptExists: false) != nil, "placeScriptMissing")
    return failures
}

private func run(_ arguments: [String], input: String) throws -> (status: Int32, output: String) {
    let process = Process(), stdin = Pipe(), stdout = Pipe()
    process.executableURL = URL(fileURLWithPath: arguments[0])
    process.arguments = Array(arguments.dropFirst())
    process.environment = ["PATH": "/usr/bin:/bin", "HOME": "/var/empty"]
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = FileHandle.nullDevice
    signal(SIGPIPE, SIG_IGN)   // a command that is done at once does not read its input
    try process.run()
    try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
    try stdin.fileHandleForWriting.close()
    let output = String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    return (process.terminationStatus, output)
}
