import AppKit
import SwiftUI
import OpenWhispererKit

/// Local engine internals — model status, the TTS server process, and logs.
/// Troubleshooting surface; a typical user never opens this.
struct AdvancedTab: View {
    @EnvironmentObject var serverManager: ServerManager
    @EnvironmentObject var dictationManager: DictationManager

    /// Whether the port answered, or nil until it has. Asked only while the server runs.
    @State private var serverReachable: Bool?
    @State private var showStoppedBanner = false
    /// What to say after "Delete models"; nil when there is nothing to say.
    @State private var deletedModelsBanner: String?
    @State private var diagnosticsCopied = false
    /// Bytes the removed Kokoro and Supertonic-3 engines (3 Nov 2026) still take on disk; their
    /// row shows only while this is above zero. Measured off the main thread on appear.
    @State private var oldVoiceFilesBytes: Int64 = 0
    @State private var oldVoiceFilesRemovedBanner = false

    var body: some View {
        OWSections {
            OWCard {
                VStack(alignment: .leading, spacing: 8) {
                    OWCardHeader(title: "Models", icon: "cpu",
                                 help: "The on-device speech models. After a deletion the selected voice downloads again at once, and Whisper the next time Open Whisperer starts.")

                    VStack(spacing: ThemeManager.drawsLines ? 8 : 0) {
                        ModernStatusRow(
                            label: "Whisper STT",
                            subtitle: dictationManager.sttModelReady
                                ? dictationManager.speechModel.displayName
                                : (dictationManager.sttStatus ?? "Loading…"),
                            port: "local",
                            status: dictationManager.sttFailed ? .error
                                : (dictationManager.sttModelReady ? .running : .starting)
                        )
                        if dictationManager.sttFailed {
                            Button(action: { dictationManager.retrySTT() }) {
                                Label("Retry", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(OWRowButtonStyle(tinted: true))
                            .padding(.bottom, ThemeManager.drawsLines ? 0 : 6)
                        }
                        OWInternalDivider()
                        ModernStatusRow(
                            label: "Spoken replies",
                            subtitle: spokenRepliesSubtitle,
                            port: "\(serverManager.port)",
                            status: spokenRepliesStatus
                        )
                    }

                    OWInternalDivider()

                    // Translation lives here, beside the model rows, because it *is* a model
                    // decision: the default turbo checkpoint cannot translate at all, so
                    // enabling this swaps the whole speech model (see `STTModelChoice`).
                    VStack(alignment: .leading, spacing: 6) {
                        OWCheckbox(
                            label: "Translate to English",
                            isOn: Binding(get: { dictationManager.translateToEnglish },
                                          set: { TranslateToggle.request($0, on: dictationManager) })
                        )
                        Text(translateHint)
                            .font(OWFont.caption(11))
                            .foregroundColor(dictationManager.sttFailed || dictationManager.translationDownload == .failed
                                             ? OWColor.warn : OWColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if dictationManager.translationDownload == .failed {
                            Button(action: { dictationManager.retryTranslationDownload() }) {
                                Label("Retry", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(OWRowButtonStyle(tinted: true))
                        }
                    }

                    // Destructive: must not look identical to "Events Log".
                    Button(action: deleteModels) {
                        Label("Delete downloaded models…", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                            .foregroundColor(OWColor.danger)
                    }
                    .buttonStyle(OWRowButtonStyle())

                    if let deletedModelsBanner {
                        Text(deletedModelsBanner)
                            .font(OWFont.body(11))
                            .foregroundColor(OWColor.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .transition(.opacity)
                    }

                    // Owner, 3 Nov 2026: Kokoro and Supertonic-3 are removed. Their files stay
                    // until the user removes them here; this row exists only while they do.
                    if oldVoiceFilesBytes > 0 {
                        OWInternalDivider()
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Old Kokoro and Supertonic-3 files: \(ModelStorage.format(oldVoiceFilesBytes)), unused since those voices were removed. Kept until removed here.")
                                .font(OWFont.caption(11))
                                .foregroundColor(OWColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button(action: removeOldVoiceFiles) {
                                Label("Remove old voice files…", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(OWRowButtonStyle())
                        }
                    }
                    if oldVoiceFilesRemovedBanner {
                        Text("Old voice files removed")
                            .font(OWFont.body(11))
                            .foregroundColor(OWColor.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .transition(.opacity)
                    }
                }
            }

            OWCard {
                VStack(alignment: .leading, spacing: 8) {
                    OWCardHeader(title: "Server", icon: "server.rack",
                                 help: "The loopback text-to-speech server (localhost only). Dictation runs separately from this.")

                    let portIsEditable = serverManager.status.portIsEditable
                    HStack(spacing: 6) {
                        if portIsEditable {
                            Button(action: { serverManager.startAll() }) {
                                Label("Start Server", systemImage: "play.fill").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(OWRowButtonStyle())
                        } else {
                            Button(action: {
                                serverManager.stopAll()
                                showStoppedBanner = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { showStoppedBanner = false }
                            }) {
                                Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(OWRowButtonStyle())
                        }
                        PortField(label: "", port: $serverManager.port, disabled: !portIsEditable)
                    }

                    if showStoppedBanner {
                        Text("Server stopped")
                            .font(OWFont.body(11))
                            .foregroundColor(OWColor.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .transition(.opacity)
                    }

                    OWStatusLine(line: serverManager.status.line(
                        port: serverManager.port, reachable: serverReachable, failure: serverManager.lastError))

                    if serverManager.status != .stopped {
                        Text(serverManager.status == .error
                             ? "Spoken replies are off until the server runs. Enter another port and click Start Server. Connected agents follow it."
                             : "Stop the server to change the port. Connected agents follow it when the server starts again.")
                            .font(OWFont.caption())
                            .foregroundColor(OWColor.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            OWCard {
                VStack(alignment: .leading, spacing: 8) {
                    OWCardHeader(title: "Diagnostics", icon: "stethoscope",
                                 help: "The events log, and a report you can paste into an issue.")

                    HStack(spacing: 6) {
                        Button(action: {
                            ConfigManager.showLog(
                                name: "Events",
                                url: Paths.appSupport.appendingPathComponent("paste_debug.log")
                            )
                        }) {
                            Label("Events Log", systemImage: "list.bullet.rectangle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle())
                    }

                    Button(action: {
                        Diagnostics.copyToClipboard(dictation: dictationManager, server: serverManager)
                        diagnosticsCopied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { diagnosticsCopied = false }
                    }) {
                        Label(diagnosticsCopied ? "Copied to clipboard" : "Copy Diagnostics",
                              systemImage: diagnosticsCopied ? "checkmark" : "stethoscope")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(OWRowButtonStyle())
                }
            }
        }
        // A real loopback probe, not just the manager's status flag.
        .onAppear {
            probeServer()
            measureOldVoiceFiles()
        }
        .onChange(of: serverManager.status) { _, _ in probeServer() }
    }

    /// Walks a few hundred MB of files, so off the main thread.
    private func measureOldVoiceFiles() {
        Task.detached(priority: .utility) {
            let bytes = ModelStorage.removedEnginesSize()
            await MainActor.run { oldVoiceFilesBytes = bytes }
        }
    }

    /// Removes only the three folders the removed engines made (`ModelStorage.removedEngineLocations`),
    /// after saying what goes and what stays. Cancel is the default button, as in Delete models.
    private func removeOldVoiceFiles() {
        var lines: [String] = []
        var total: Int64 = 0
        for loc in ModelStorage.removedEngineLocations {
            let bytes = ModelStorage.size(of: loc.url)
            total += bytes
            if bytes > 0 { lines.append("•  \(loc.name): \(ModelStorage.format(bytes))") }
        }
        guard total > 0 else {
            oldVoiceFilesBytes = 0
            return
        }
        let alert = NSAlert()
        ThemeManager.styleAlert(alert)
        alert.alertStyle = .warning
        alert.messageText = "Remove the old Kokoro and Supertonic-3 files?"
        alert.informativeText = "Frees \(ModelStorage.format(total)):\n\n"
            + lines.joined(separator: "\n")
            + "\n\nOnly these folders in ~/.cache/fluidaudio/Models are removed. Pocket TTS and the Whisper model are not touched. "
            + "Another app that uses Kokoro or Supertonic-3 may share these folders; it would download its copy again."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        alert.buttons[0].keyEquivalent = ""
        alert.buttons[1].keyEquivalent = "\r"
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        ModelStorage.deleteRemovedEngines()
        oldVoiceFilesBytes = ModelStorage.removedEnginesSize()
        oldVoiceFilesRemovedBanner = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { oldVoiceFilesRemovedBanner = false }
    }

    /// "Pocket TTS, English", and the model's state while it isn't ready.
    private var spokenRepliesSubtitle: String {
        if serverManager.status == .error { return serverManager.lastError }
        let state = serverManager.voiceState()
        return state.isReady ? serverManager.ttsModel : serverManager.voiceStatusLine()
    }

    /// The server's own status, except that a running server whose voice model isn't ready yet
    /// (or failed) doesn't show as running: no reply is spoken until it is.
    private var spokenRepliesStatus: VoiceServerStatus {
        guard serverManager.status == .running else { return serverManager.status }
        let state = serverManager.voiceState()
        if state.isProblem { return .error }
        return state.isWorking ? .starting : .running
    }

    private var translateHint: String {
        // A failed swap leaves translation *selected* but no model resident, so saying it
        // works would be a lie and the user would have no idea why dictation went quiet.
        if dictationManager.sttFailed {
            return dictationManager.translateToEnglish
                ? "The translation model couldn't be loaded, so dictation is unavailable. Turn this off to go back to the normal speech model, or retry from the model row above."
                : "The speech model couldn't be loaded. Dictation is unavailable until it can be."
        }
        if dictationManager.translationDownload != .none {
            // The status is about this download once the normal model works.
            return dictationManager.sttModelReady
                ? dictationManager.sttStatus ?? TranslationModelText.downloading(percent: nil)
                : TranslationModelText.downloadComesNext
        }
        if !dictationManager.sttModelReady, dictationManager.translateToEnglish {
            return TranslationModelText.gettingReady
        }
        return dictationManager.translateToEnglish
            ? "Speak any language: it is typed in English. Uses a larger speech model, so dictation takes about twice as long, and the spoken language is detected automatically (your Dictation → Language choice is ignored while this is on)."
            : "Off: transcripts stay in the language you speak."
    }

    private func probeServer() {
        serverReachable = nil
        guard serverManager.status == .running else { return }
        serverManager.probe { serverReachable = $0 }
    }

    /// A SwiftUI `.alert` was unreliable inside the old popover; the standalone
    /// window makes that moot, but NSAlert stays for consistency with other confirms.
    private func deleteModels() {
        let total = ModelStorage.breakdown().total
        let alert = NSAlert()
        ThemeManager.styleAlert(alert)
        alert.alertStyle = .warning
        alert.messageText = "Delete downloaded models?"
        alert.informativeText = ModelStorage.confirmationMessage()
        if total == 0 {
            alert.addButton(withTitle: "OK")
        } else {
            alert.addButton(withTitle: "Delete")
            alert.addButton(withTitle: "Cancel")
            alert.buttons[0].keyEquivalent = ""
            alert.buttons[1].keyEquivalent = "\r"
        }
        NSApp.activate(ignoringOtherApps: true)
        let choice = alert.runModal()   // shown in both cases: "nothing to delete" is an answer too
        guard total > 0, choice == .alertFirstButtonReturn else { return }
        Task { @MainActor in
            let serverIsBack = await serverManager.deleteModels()
            oldVoiceFilesBytes = ModelStorage.removedEnginesSize()
            deletedModelsBanner = serverIsBack
                ? "Models deleted. The selected voice is downloading again."
                : "Models deleted. The selected voice downloads again when the server starts."
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            deletedModelsBanner = nil
        }
    }
}
