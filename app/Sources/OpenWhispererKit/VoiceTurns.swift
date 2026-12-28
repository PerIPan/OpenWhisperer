import Foundation

/// The dictations whose reply is still to be spoken: one small file per dictation in the
/// `voice_turns` folder, named by the text's hash (`VoiceSignal.canonicalHash`). The agent's hook
/// removes the file of the prompt it recognises, so a second dictation never takes the place of
/// one that is not submitted yet. A single `voice_turn` file did, through 2.1.1; the hooks and Pi
/// still read it.
public struct VoiceTurns {
    /// How long a dictation can still be submitted, in seconds. The hooks and Pi hold the same.
    public static let lifetime = 900

    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// Record a dictation. Returns its hash.
    @discardableResult
    public func record(_ text: String, now: Date = Date()) throws -> String {
        let hash = VoiceSignal.canonicalHash(text)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try VoiceSignal.signalContents(hash: hash, timestamp: Int(now.timeIntervalSince1970))
            .write(to: folder.appendingPathComponent(hash), atomically: true, encoding: .utf8)
        return hash
    }

    /// Forget a dictation that was never typed: no prompt can claim it.
    public func remove(_ text: String) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(VoiceSignal.canonicalHash(text)))
    }

    /// Whether one of these dictations is still waiting and at most `seconds` old.
    public func isWaiting(anyOf hashes: Set<String>, within seconds: Int, now: Date = Date()) -> Bool {
        hashes.contains { hash in
            (Self.age(of: folder.appendingPathComponent(hash), now: now) ?? .max) <= seconds
        }
    }

    /// Whether the reply to a dictation can be spoken, for the speaker in the menu bar. Not with the
    /// voice server off, and not in "Only when I'm needed" (`tts_response_mode` = `needed`), where the
    /// model says something at the end of the turn or nothing at all. Never more than "can": a
    /// project's own OW_TTS_RESPONSE, a prompt edited before Return, and whether the agent is
    /// connected are not known here.
    public static func replyCanBeSpoken(serverRuns: Bool, responseMode: String?) -> Bool {
        serverRuns && responseMode?.trimmingCharacters(in: .whitespacesAndNewlines) != "needed"
    }

    /// Delete what is older than `lifetime`, and any file here that is not a dictation's.
    public func sweep(now: Date = Date()) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files { Self.sweep(file, now: now) }
    }

    /// The same for one file (the single `voice_turn` of 2.1.1 and before).
    public static func sweep(_ file: URL, now: Date = Date()) {
        if (age(of: file, now: now) ?? .max) > lifetime { try? FileManager.default.removeItem(at: file) }
    }

    /// Seconds since the dictation, `nil` for a file that holds none. A time in the future (the
    /// clock was set back) counts as none, or the file would stay until the clock catches up.
    private static func age(of file: URL, now: Date) -> Int? {
        guard let body = try? String(contentsOf: file, encoding: .utf8),
              let line = body.split(separator: "\n").dropFirst().first, let written = Int(line) else { return nil }
        let age = Int(now.timeIntervalSince1970) - written
        return age < -60 ? nil : max(age, 0)
    }
}
