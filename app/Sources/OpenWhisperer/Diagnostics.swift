import AppKit
import AVFoundation
import ApplicationServices
import OpenWhispererKit

/// One-shot diagnostics report for support: everything needed to triage a
/// "models won't download / dictation won't start" report without a screen share.
/// Assembled synchronously from cheap checks; copied to the clipboard by the UI.
enum Diagnostics {
    @MainActor
    static func report(dictation: DictationManager, server: ServerManager) -> String {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

        var lines: [String] = []
        lines.append("=== OpenWhisperer Diagnostics ===")
        lines.append("App: \(version) (\(build))")
        lines.append("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("Date: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("")

        lines.append("— Permissions —")
        lines.append("Accessibility: \(AXIsProcessTrusted() ? "granted" : "NOT granted")")
        lines.append("Microphone: \(micPermission)")
        lines.append("")

        lines.append("— Speech model (WhisperKit) —")
        let model = dictation.speechModel
        lines.append("Active: \(model.displayName) (\(model.modelName))")
        lines.append("Translate to English: \(SpeechTranscriber.activeChoice.canTranslate ? "on" : "off")")
        switch dictation.translationDownload {
        case .none: break
        case .running: lines.append("Translation model: downloading, dictation is not translated yet")
        case .failed: lines.append("Translation model: NOT downloaded, dictation is not translated")
        }
        lines.append("Cached on disk: \(SpeechTranscriber.isModelCached(model) ? "yes" : "no")")
        lines.append("Ready: \(dictation.sttModelReady ? "yes" : "no")\(dictation.sttFailed ? " (FAILED)" : "")")
        if let status = dictation.sttStatus { lines.append("Status: \(status)") }
        if let error = dictation.error { lines.append("Last error: \(error)") }
        lines.append("")

        lines.append("— Voice (Pocket TTS, the only engine) —")
        lines.append("Program bundled: \(PocketSpeaker.program != nil ? "yes" : "no (not a packaged app — nothing is spoken)")")
        let onDisk = PocketTTS.models.filter {
            FileManager.default.fileExists(atPath: PocketSpeaker.weights($0).path)
        }.map(\.name)
        lines.append("Models on disk: \(onDisk.isEmpty ? "none" : onDisk.joined(separator: ", "))")
        lines.append("Selected voice: \(server.selectedVoice.id) (\(server.ttsModel))")
        // Every model that has a state beyond "not asked for yet", the selected voice's always.
        let selectedModel = server.selectedVoice.model
        for model in PocketTTS.models {
            let state = server.state(of: model)
            guard model == selectedModel || state != .notStarted else { continue }
            lines.append(PocketReadiness.statusLine(for: model, state: state, now: Date()))
        }
        for id in server.voiceFileStates.filter({ $0.value.isProblem }).keys.sorted() {
            lines.append(server.voiceStatusLine(for: id))
        }
        if let moved = try? String(contentsOf: Paths.voiceMovedNote, encoding: .utf8) {
            lines.append("Voice moved at upgrade: \(moved.trimmingCharacters(in: .whitespacesAndNewlines)) (Kokoro and Supertonic-3 removed)")
        }
        lines.append("Server: \(server.status) on port \(server.port)")
        if !server.lastError.isEmpty { lines.append("Server's last error: \(server.lastError)") }
        let oldVoiceFiles = ModelStorage.removedEnginesSize()
        if oldVoiceFiles > 0 {
            lines.append("Kokoro and Supertonic-3 files: \(ModelStorage.format(oldVoiceFiles)) in ~/.cache/fluidaudio/Models, unused — Settings → Advanced → Remove old voice files deletes them")
        }
        lines.append("")

        lines.append("— Agents —")
        for platform in Platform.allCases {
            lines.append("\(platform.label): \(ConfigManager.agentSetup.diagnosticLine(of: platform.agent))")
        }
        lines.append("")

        lines.append("— Disk —")
        if let free = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage {
            lines.append("Free space: \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file))")
        }
        lines.append("")

        lines.append(logTail(name: "paste_debug.log",
                             url: Paths.appSupport.appendingPathComponent("paste_debug.log")))
        return lines.joined(separator: "\n").replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    @MainActor
    static func copyToClipboard(dictation: DictationManager, server: ServerManager) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(report(dictation: dictation, server: server), forType: .string)
    }

    private static var micPermission: String {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return "granted"
        case .denied: return "DENIED"
        case .restricted: return "restricted"
        case .notDetermined: return "not asked yet"
        @unknown default: return "unknown"
        }
    }

    /// Last lines of a log file, size-capped so a huge log can't bloat the report.
    private static func logTail(name: String, url: URL, lines maxLines: Int = 15) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return "— \(name) — (not present)"
        }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let readFrom = size > 16_384 ? size - 16_384 : 0
        try? handle.seek(toOffset: readFrom)
        // Lossy: the cap can cut a character in two.
        let text = DiagLogTrim.withoutHeardText(String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self))
        let tail = text.split(separator: "\n").suffix(maxLines).joined(separator: "\n")
        return "— \(name) (last \(maxLines) lines) —\n\(tail)"
    }
}
