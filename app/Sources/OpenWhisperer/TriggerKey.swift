import Foundation

/// The key that starts dictation. Settings → Dictation and first-run setup both choose it through
/// `choose(_:)`, so it works at once: until 2.1.1 they only stored it, and the overlay named a key
/// that did nothing before a restart. `HookTests` keeps the file written here only.
enum TriggerKey {
    static var stored: PTTKey {
        let saved = try? String(contentsOf: Paths.pttHotkey, encoding: .utf8)
        return saved.flatMap { PTTKey(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? .ctrl
    }

    /// Store `key` and use it from the next press on.
    static func choose(_ key: PTTKey) {
        try? key.rawValue.write(to: Paths.pttHotkey, atomically: true, encoding: .utf8)
        if let manager = AppDelegate.shared?.hotkeyManager { apply(key, to: manager) }
    }

    static func apply(_ key: PTTKey, to manager: HotkeyManager) {
        // Setting it resets a press in progress, so an unchanged key is left alone.
        if manager.pttKey != key { manager.pttKey = key }
        TranscriptionOverlay.shared.pttKeyLabel = key.label
    }
}
