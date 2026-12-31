import SwiftUI
import ServiceManagement
import OpenWhispererKit

/// "Is everything OK" tab: first-run/model health, startup, the canonical permission
/// list, and the version footer.
struct GeneralTab: View {
    @EnvironmentObject var serverManager: ServerManager
    @EnvironmentObject var selection: SettingsSelection
    @EnvironmentObject var dictationManager: DictationManager
    @EnvironmentObject var accessibilityManager: AccessibilityManager
    @ObservedObject private var themeManager = ThemeManager.shared
    @ObservedObject private var updates = UpdateChecker.shared

    /// `.requiresApproval` counts as on: it is asked for, and waits for the user in System Settings.
    @State private var loginItem: SMAppService.Status = .notRegistered
    @State private var loginItemError: String?
    private static let loginItemQueue = DispatchQueue(label: "com.openwhisperer.login-item", qos: .userInitiated)
    @State private var diagnosticsCopied = false

    var body: some View {
        OWSections {
            modelLoadingBanner
            serverProblemBanner
            voiceProblemBanner
            aboutCard

            OWCard {
                VStack(alignment: .leading, spacing: 8) {
                    OWCardHeader(title: allPermissionsGranted ? "Permissions" : "Permissions Required",
                                 icon: "lock.shield",
                                 help: "macOS grants Open Whisperer needs: Accessibility (type into the focused app), Microphone (record dictation), and Speech Recognition (hands-free wake words). Click a row to open Settings.")

                    OWPermissionRow(label: "Accessibility", granted: accessibilityManager.isGranted) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .help("Lets the app type dictated text into the focused app. The clipboard is never touched.")

                    OWPermissionRow(label: "Microphone", granted: dictationManager.recorder.micPermission) {
                        dictationManager.recorder.openMicSettings()
                    }
                    .help("Lets the app record your microphone to capture dictation.")

                    // Hands-free only — don't nag for a grant the current mode never uses.
                    if dictationManager.interactionMode == .handsFree {
                        OWPermissionRow(label: "Speech Recognition",
                                        granted: dictationManager.keywordDetector.permissionGranted) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .help("Hands-Free only: Apple Speech detects the wake words \"initiate\" and \"hold on\".")
                    } else {
                        Text("Speech Recognition is only needed in Hands-Free mode.")
                            .font(OWFont.caption())
                            .foregroundColor(OWColor.inkFaint)
                    }
                }
            }

            themesCard
            startupCard
        }
        // Version now lives in the tab bar (right of the tabs), so no footer here.
        .onAppear {
            // Re-read mic/speech authorization on every appearance so a grant (or
            // revocation) made in System Settings shows up without relaunching.
            // Accessibility has its own continuous poll. Speech only in hands-free —
            // otherwise we'd re-request a permission that mode never uses.
            dictationManager.recorder.checkPermission()
            if dictationManager.interactionMode == .handsFree {
                dictationManager.keywordDetector.checkPermission()
            }
            updateLoginItem()
        }
        // Back from System Settings, where the login item is approved.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            updateLoginItem()
        }
    }

    /// Reads the login item's status, after registering or unregistering it when `enable` is set —
    /// only a click sets it. All of it are synchronous XPC calls to launchservicesd that can block
    /// for seconds, so they stay off the main thread, one after the other: the last one decides.
    private func updateLoginItem(enable: Bool? = nil) {
        Self.loginItemQueue.async {
            let service = SMAppService.mainApp
            var failure: String?
            do {
                if let enable { enable ? try service.register() : try service.unregister() }
            } catch {
                NSLog("Login item toggle failed: \(error)")
                failure = error.localizedDescription
            }
            let status = service.status
            DispatchQueue.main.async {
                loginItem = status
                if enable != nil { loginItemError = status == .requiresApproval ? nil : failure }
            }
        }
    }

    /// Appearance picker. Sits above Startup so the set-once login toggle stays last.
    private var themesCard: some View {
        OWCard {
            VStack(alignment: .leading, spacing: 10) {
                OWCardHeader(title: "Themes", icon: "paintpalette",
                             help: OWTheme.explanation)

                OWPickerRow(label: "Theme", labelWidth: 74) {
                    OWMenuPicker(
                        selection: Binding(
                            get: { themeManager.theme.rawValue },
                            set: { themeManager.theme = OWTheme.parse($0) }
                        ),
                        options: OWTheme.allCases.map { ($0.rawValue, $0.label) })
                        .frame(maxWidth: .infinity)
                }

                // Matches the Dictation tab's mode caption (11pt / inkSoft) rather than the
                // fainter 10pt default — this line carries the follows-system-vs-fixed caveat,
                // so it is the last place to under-emphasise.
                themeLine(themeManager.theme.summary)
                if let note = themeManager.theme.filledNote(reduceTransparency: ThemeManager.reducesTransparency) {
                    themeLine(note)
                }
            }
        }
    }

    private func themeLine(_ text: String) -> some View {
        Text(text)
            .font(OWFont.caption(11))
            .foregroundColor(OWColor.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The pane's name as macOS shows it: Apple's Mac User Guide has "Login Items" for macOS 14 and
    /// "Login Items & Extensions" for macOS 15 and later.
    private static var loginItemsPane: String {
        if #available(macOS 15, *) { return "Login Items & Extensions" }
        return "Login Items"
    }

    /// Set-once preference, so it sits last — below Permissions, which is the tab's
    /// actionable content (a missing grant breaks dictation outright).
    private var startupCard: some View {
        OWCard {
            VStack(alignment: .leading, spacing: 10) {
                OWCardHeader(title: "Startup", icon: "power",
                             help: "Launch Open Whisperer automatically when you log in, and whether it checks GitHub once a day for a newer release.")
                OWCheckbox(label: "Launch at login", isOn: Binding(
                    get: { loginItem == .enabled || loginItem == .requiresApproval },
                    set: { enable in
                        loginItem = enable ? .enabled : .notRegistered   // the real status follows
                        updateLoginItem(enable: enable)
                    }
                ))
                if loginItem == .requiresApproval {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Not on yet: macOS asks for your approval. Turn Open Whisperer on in System Settings, General, \(Self.loginItemsPane).")
                            .font(OWFont.caption(11))
                            .foregroundColor(OWColor.warn)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                            .buttonStyle(OWRowButtonStyle())
                    }
                } else if let loginItemError {
                    Text("Launch at login could not be changed: \(loginItemError)")
                        .font(OWFont.caption(11))
                        .foregroundColor(OWColor.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    OWCheckbox(label: "Check for updates", isOn: Binding(
                        get: { updates.isEnabled },
                        set: { updates.setEnabled($0) }
                    ))
                    if updates.isEnabled {
                        Button("Check now") { updates.checkNow() }
                            .buttonStyle(.link)
                            .foregroundColor(OWColor.link)   // else the ink colour every window sets
                            .underline(ThemeManager.drawsLines, color: OWColor.checkboxBorder)
                            .font(OWFont.caption(11))
                    }
                }
                Text(updates.lastResult ?? "Once a day, asks GitHub for the latest version number. Nothing about you or your dictation is sent.")
                    .font(OWFont.caption(11))
                    .foregroundColor(OWColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Speech Recognition is hands-free-only, so it counts toward "all granted" only in
    /// that mode — otherwise a hold-to-talk user who never granted it reads as incomplete.
    private var allPermissionsGranted: Bool {
        let speechNeeded = dictationManager.interactionMode == .handsFree
        return accessibilityManager.isGranted
            && dictationManager.recorder.micPermission
            && (!speechNeeded || dictationManager.keywordDetector.permissionGranted)
    }

    // MARK: - About

    /// Identity block: wordmark, version, and what the app actually is — the engines
    /// and the headline features. The version used to sit in the tab bar, where it
    /// read as a fifth, disabled tab.
    private var aboutCard: some View {
        // The version stands in the name's line, so on the flat page the description may run under it. Not
        // while an update is shown: its link stands on the second line.
        let runsUnder = ThemeManager.drawsLines && updates.available == nil
        return OWCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    OWAppLogo(side: ThemeManager.drawsLines ? 28 : 40).owMark(spacing: 10)
                    VStack(alignment: .leading, spacing: ThemeManager.drawsLines ? 9 : 2) {
                        Text("Open Whisperer")
                            .font(OWFont.title(17))
                            .foregroundColor(OWColor.ink)
                        Text("Voice mode for your coding agent: dictation in, spoken replies out. Everything runs on this Mac; nothing you say or type leaves it.")
                            .font(OWFont.caption(11))
                            .foregroundColor(OWColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.trailing, runsUnder ? -26 : 0)   // the row's two gaps and the spacer
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                            .font(OWFont.value())
                            .foregroundColor(OWColor.value)
                        if let release = updates.available {
                            Button("\(release.version) available") { updates.openReleasePage() }
                                .buttonStyle(.link)
                                .foregroundColor(OWColor.link)   // else the ink colour every window sets
                                .underline(ThemeManager.drawsLines, color: OWColor.checkboxBorder)
                                .font(OWFont.caption(11))
                        }
                    }
                    // Beside the name's line, whose letters are taller.
                    .padding(.top, ThemeManager.drawsLines ? 6 : 0)
                    .fixedSize(horizontal: runsUnder, vertical: false)
                    .frame(width: runsUnder ? 0 : nil, alignment: .trailing)
                }
                .owMarkedRow(spacing: 10)

                OWInternalDivider()

                // Counts are read from the rosters, never written here: the previous
                // hardcoded copy ("9 languages, plus Supertonic-3 for Dutch, German,
                // Polish, Russian and Ukrainian") silently went stale when the pickers
                // were widened, and shipped wrong.
                // Model name is read from the active checkpoint, never written here: it
                // changes when "Translate to English" swaps the model, and the hardcoded
                // copy in this card has already shipped stale once.
                engineRow(icon: "waveform",
                          title: "Speech to text",
                          name: dictationManager.speechModel.displayName,
                          detail: "on this Mac, \(SettingsData.supportedLanguages.count) languages")
                engineRow(icon: "speaker.wave.2",
                          title: "Text to speech",
                          name: "Pocket TTS",
                          detail: "\(TTSVoiceRegistry.allVoices.count) voices across \(TTSVoiceRegistry.languageCount) languages, on the CPU")

                OWInternalDivider()

                Text("Three ways to dictate (hold, press, or hands-free), spoken replies for Claude Code, Codex, Pi and Antigravity, and a live transcription overlay. Settings → Advanced can also translate what you say into English as you dictate.")
                    .font(OWFont.caption(11))
                    .foregroundColor(OWColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func engineRow(icon: String, title: String, name: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            OWSign(symbol: icon, inRow: true).owMark(width: 14, spacing: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(OWFont.body(11))
                    .foregroundColor(OWColor.ink)
                (Text(name).font(ThemeManager.drawsLines ? OWFont.value() : OWFont.caption(11)).foregroundColor(OWColor.value) + Text(": " + detail).font(OWFont.caption(11)))
                    .foregroundColor(OWColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .owMarkedRow(spacing: 8)
    }

    // MARK: - First-run signals

    @ViewBuilder
    private var modelLoadingBanner: some View {
        // The translation model's files are on their way too, while the normal model works.
        let sttLoading = !dictationManager.sttFailed
            && (!dictationManager.sttModelReady || dictationManager.translationDownload == .running)
        // The server is up as soon as its port is bound; replies are spoken only once the selected
        // voice's model is ready (owner, 3 Nov 2026: no other voice stands in meanwhile).
        let ttsLoading = serverManager.status == .starting || serverManager.voiceState().isWorking
        if dictationManager.sttFailed {
            OWCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(OWColor.danger)
                            .owMark(spacing: 6)
                        Text("Speech model failed to load")
                            .font(OWFont.body(11).weight(.semibold))
                            .foregroundColor(OWColor.ink)
                    }
                    .owMarkedRow(spacing: 6)
                    Text(dictationManager.sttStatus ?? "Speech model failed to load.")
                        .font(OWFont.caption(11))
                        .foregroundColor(OWColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    if dictationManager.translateToEnglish {
                        Text(TranslationModelText.failedNote)
                            .font(OWFont.caption(11))
                            .foregroundColor(OWColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(action: { TranslateToggle.request(false, on: dictationManager) }) {
                            Label(TranslationModelText.switchOff, systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle())
                    }
                    HStack(spacing: 6) {
                        Button(action: { dictationManager.retrySTT() }) {
                            Label("Retry", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle(tinted: true))
                        Button(action: {
                            Diagnostics.copyToClipboard(dictation: dictationManager, server: serverManager)
                            diagnosticsCopied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { diagnosticsCopied = false }
                        }) {
                            Label(diagnosticsCopied ? "Copied" : "Copy Diagnostics",
                                  systemImage: diagnosticsCopied ? "checkmark" : "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle())
                    }
                    if ttsLoading {
                        HStack(alignment: ThemeManager.drawsLines ? .top : .center, spacing: 6) {
                            ProgressView().controlSize(.small).frame(height: ThemeManager.drawsLines ? 17 : nil).owMark(spacing: 6)
                            Text(voiceLoadingLine)
                                .font(OWFont.caption(11))
                                .foregroundColor(OWColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .owMarkedRow(spacing: 6)
                    }
                }
            }
        } else if sttLoading || ttsLoading {
            OWCard {
                HStack(alignment: ThemeManager.drawsLines ? .top : .center, spacing: 9) {
                    ProgressView().controlSize(.small).frame(height: ThemeManager.drawsLines ? 17 : nil).owMark(spacing: 9)
                    VStack(alignment: .leading, spacing: ThemeManager.drawsLines ? 6 : 1) {
                        Text("Preparing models…")
                            .font(OWFont.body(11).weight(.semibold))
                            .foregroundColor(OWColor.ink)
                        if sttLoading {
                            Text(dictationManager.sttStatus ?? "Loading the speech model…")
                                .font(OWFont.caption(11))
                                .foregroundColor(OWColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if ttsLoading {
                            Text(voiceLoadingLine)
                                .font(OWFont.caption(11))
                                .foregroundColor(OWColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .owMarkedRow(spacing: 9)
            }
        }
    }

    /// What the voice side is waiting for: its model (with the download in MB), or the server.
    private var voiceLoadingLine: String {
        guard serverManager.voiceState().isWorking else { return "Starting the voice server…" }
        // With the server off, its banner says why replies are not spoken; the model alone won't do.
        return serverManager.voiceStatusLine()
            + (serverManager.status == .running ? ". Replies are spoken once it is ready." : "")
    }

    /// The voice server could not start, most often because its port is taken, or it stopped by
    /// itself: no agent can reach `speak`. The port is in Advanced.
    @ViewBuilder
    private var serverProblemBanner: some View {
        if serverManager.status == .error {
            OWCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "speaker.slash.fill")
                            .font(.system(size: 11))
                            .foregroundColor(OWColor.warn)
                            .owMark(spacing: 6)
                        Text("Replies are not spoken")
                            .font(OWFont.body(11).weight(.semibold))
                            .foregroundColor(OWColor.ink)
                    }
                    .owMarkedRow(spacing: 6)
                    Text(serverManager.lastError)
                        .font(OWFont.caption(11))
                        .foregroundColor(OWColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Button(action: { selection.tab = .advanced }) {
                            Label("Change the Port…", systemImage: "wrench.and.screwdriver").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle(tinted: true))
                        Button(action: { serverManager.startAll() }) {
                            Label("Try Again", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle())
                    }
                }
            }
        }
    }

    /// The selected voice's model failed, rests after failed lines, or can't run: every reply is
    /// silent until it recovers, so say so here rather than only in a log.
    @ViewBuilder
    private var voiceProblemBanner: some View {
        if serverManager.voiceState().isProblem {
            OWCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "speaker.slash.fill")
                            .font(.system(size: 11))
                            .foregroundColor(OWColor.warn)
                            .owMark(spacing: 6)
                        Text("Replies are not spoken")
                            .font(OWFont.body(11).weight(.semibold))
                            .foregroundColor(OWColor.ink)
                    }
                    .owMarkedRow(spacing: 6)
                    Text(serverManager.voiceStatusLine() + ".")
                        .font(OWFont.caption(11))
                        .foregroundColor(OWColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Button(action: { serverManager.retryVoice() }) {
                            Label("Try Again", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle(tinted: true))
                        Button(action: {
                            Diagnostics.copyToClipboard(dictation: dictationManager, server: serverManager)
                            diagnosticsCopied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { diagnosticsCopied = false }
                        }) {
                            Label(diagnosticsCopied ? "Copied" : "Copy Diagnostics",
                                  systemImage: diagnosticsCopied ? "checkmark" : "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OWRowButtonStyle())
                    }
                }
            }
        }
    }
}
