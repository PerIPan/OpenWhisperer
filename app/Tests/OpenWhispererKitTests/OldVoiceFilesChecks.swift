import Foundation
import OpenWhispererKit

/// The removed engines' files (Kokoro and Supertonic-3, owner, 3 Nov 2026) sit inside FluidAudio's
/// shared cache, beside whatever other apps keep there. Removing them is the one destructive path
/// this change adds, so it is run here on a throwaway folder: exactly the three folders go, nothing
/// beside them, and the parents only when that left them empty.
func oldVoiceFilesFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("OldVoiceFiles: \(label)") }
    }
    let fm = FileManager.default

    func makeHome(_ folders: [String]) -> URL {
        let home = fm.temporaryDirectory.appendingPathComponent("owold-\(UUID().uuidString)")
        for folder in folders {
            let dir = OldVoiceFiles.modelsFolder(home: home).appendingPathComponent(folder)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? Data(repeating: 1, count: 4096).write(to: dir.appendingPathComponent("weights.bin"))
        }
        return home
    }

    // The three folders, by name, under ~/.cache/fluidaudio/Models — never the cache itself.
    let home = URL(fileURLWithPath: "/Users/someone")
    let paths = OldVoiceFiles.folders(home: home).map(\.url.path)
    check("three folders", paths.count == 3)
    check("Kokoro voices listed", paths.contains("/Users/someone/.cache/fluidaudio/Models/kokoro-82m-coreml"))
    check("Kokoro lexicon listed", paths.contains("/Users/someone/.cache/fluidaudio/Models/kokoro"))
    check("Supertonic-3 listed", paths.contains("/Users/someone/.cache/fluidaudio/Models/supertonic-3"))
    check("the shared cache itself is never listed",
          !paths.contains("/Users/someone/.cache/fluidaudio") && !paths.contains("/Users/someone/.cache/fluidaudio/Models"))

    // Another app's model beside ours survives, and so do the folders that hold it.
    do {
        let h = makeHome(["kokoro", "kokoro-82m-coreml", "supertonic-3", "silero-vad"])
        defer { try? fm.removeItem(at: h) }
        check("size counts the three", OldVoiceFiles.size(home: h) > 0)
        OldVoiceFiles.remove(home: h)
        let models = OldVoiceFiles.modelsFolder(home: h)
        for folder in ["kokoro", "kokoro-82m-coreml", "supertonic-3"] {
            check("\(folder) removed", !fm.fileExists(atPath: models.appendingPathComponent(folder).path))
        }
        check("another app's model kept", fm.fileExists(atPath: models.appendingPathComponent("silero-vad/weights.bin").path))
        check("size is 0 after removal", OldVoiceFiles.size(home: h) == 0)
    }

    // Only ours there: the empty FluidAudio folders go too, the home folder stays.
    do {
        let h = makeHome(["kokoro", "supertonic-3"])
        defer { try? fm.removeItem(at: h) }
        OldVoiceFiles.remove(home: h)
        check("empty Models folder removed", !fm.fileExists(atPath: OldVoiceFiles.modelsFolder(home: h).path))
        check("empty fluidaudio folder removed",
              !fm.fileExists(atPath: h.appendingPathComponent(".cache/fluidaudio").path))
        check(".cache kept", fm.fileExists(atPath: h.appendingPathComponent(".cache").path))
    }

    // A file FluidAudio keeps at the cache's top level keeps it.
    do {
        let h = makeHome(["kokoro"])
        defer { try? fm.removeItem(at: h) }
        try? Data().write(to: h.appendingPathComponent(".cache/fluidaudio/settings.json"))
        OldVoiceFiles.remove(home: h)
        check("non-empty fluidaudio folder kept",
              fm.fileExists(atPath: h.appendingPathComponent(".cache/fluidaudio/settings.json").path))
    }

    // Nothing there: nothing happens, nothing throws.
    do {
        let h = fm.temporaryDirectory.appendingPathComponent("owold-\(UUID().uuidString)")
        check("absent is size 0", OldVoiceFiles.size(home: h) == 0)
        OldVoiceFiles.remove(home: h)
        check("absent stays absent", !fm.fileExists(atPath: h.path))
    }

    // Delete models' confirmation (review, 4 Nov 2026): it said every model listed re-downloads,
    // which is false for a removed engine's files, and it didn't warn — as "Remove old voice
    // files" does — that another app using FluidAudio may share those folders.
    let lines = ["•  Whisper STT model — 1.5 GB", "•  Kokoro voices (removed engine) — 300 MB"]
    let withOld = OldVoiceFiles.deleteModelsMessage(lines: lines, freed: "1.8 GB", removedEngines: ["Kokoro", "Supertonic-3"])
    check("delete message lists what goes", withOld.hasPrefix("Frees 1.8 GB:\n\n" + lines.joined(separator: "\n")))
    check("delete message: what comes back, and when",
          withOld.contains("The selected voice downloads again right away, or when the server starts if it is stopped. "
              + "Whisper downloads again the next time Open Whisperer starts."))
    check("delete message: removed engines are gone for good",
          withOld.contains("Kokoro and Supertonic-3 files are removed for good and never downloaded again."))
    check("delete message: another FluidAudio app may share them",
          withOld.contains("Another app that uses FluidAudio may share those folders; it would download its own copy again."))
    check("delete message: never promises every model returns", !withOld.contains("The models re-download"))
    let current = OldVoiceFiles.deleteModelsMessage(lines: ["•  Whisper STT model — 1.5 GB"], freed: "1.5 GB", removedEngines: [])
    check("delete message without old files says nothing of them", !current.contains("FluidAudio") && !current.contains("for good"))
    let three = OldVoiceFiles.deleteModelsMessage(lines: [], freed: "1 GB", removedEngines: ["Kokoro", "Supertonic-3", "Parakeet"])
    check("delete message names three engines", three.contains("Kokoro, Supertonic-3 and Parakeet files are removed for good"))
    return failures
}
