import Foundation

/// Whether first-run setup has been seen. There is nothing to install: both models download and
/// load by themselves, and report on `DictationManager` and `ServerManager`.
struct SetupManager {
    var isSetupComplete: Bool {
        FileManager.default.fileExists(atPath: Paths.setupComplete.path)
    }

    /// Written when the setup window closes, however it closes.
    func markComplete() {
        guard !isSetupComplete else { return }
        Paths.ensureDirectories()
        do {
            try "done".write(to: Paths.setupComplete, atomically: true, encoding: .utf8)
        } catch {
            NSLog("Setup: failed to write completion marker (\(Paths.setupComplete.path)): \(error) — will re-run next launch")
        }
    }
}
