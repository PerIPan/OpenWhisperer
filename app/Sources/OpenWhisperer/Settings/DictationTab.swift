import SwiftUI
import OpenWhispererKit

/// The whole speech→typed-text pipeline: trigger, live feedback, overlay, language,
/// vocabulary, and where the text lands.
struct DictationTab: View {
    @EnvironmentObject var dictationManager: DictationManager
    @ObservedObject private var overlay = TranscriptionOverlay.shared

    // How you talk
    @State private var selectedPTTKey = PTTKey.ctrl
    @State private var silenceThreshold: Int = 3
    @State private var overlayStyle: OverlayStyle = .defaultStyle

    // Language & vocabulary
    @State private var selectedLanguage = "en"
    @State private var vocabulary = ""

    // App focus
    @State private var autoSubmit = false
    @State private var autoFocusEnabled = false
    @State private var autoFocusReturn = false
    @State private var focusAppName = ""
    @State private var focusSelection = "Code"   // visual default; only written on explicit toggle
    @State private var customFocusApp = ""
    @State private var installedApps: [AppEntry] = []
    @State private var saveDebounce: DispatchWorkItem?

    var body: some View {
        OWSections {
            howYouTalkCard
            languageCard
            appFocusCard
        }
        .onAppear(perform: load)
    }

    // MARK: - How you talk

    private var howYouTalkCard: some View {
        OWCard {
            VStack(alignment: .leading, spacing: 10) {
                OWCardHeader(title: "How you talk", icon: ThemeManager.drawsLines ? "mic" : "mic.fill",
                             help: "How you start dictation (Hold-to-Talk, Press-to-Talk or Hands-Free), the trigger key, and how the app listens.")

                OWPickerRow(label: "Mode", labelWidth: 74) {
                    OWMenuPicker(selection: Binding(get: { dictationManager.interactionMode },
                                                    set: { dictationManager.choose($0) }),
                                 options: InteractionMode.allCases.map { (id: $0, label: $0.label) })
                        .frame(maxWidth: .infinity)
                }

                Text(dictationManager.interactionMode.description)
                    .font(OWFont.caption(11))
                    .foregroundColor(OWColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                OWInternalDivider()

                // Contextual permission mirror: the canonical list lives in General, but a
                // missing mic blocks dictation entirely, so surface it right here too.
                if !dictationManager.recorder.micPermission {
                    Button(action: { dictationManager.recorder.openMicSettings() }) {
                        Label("Grant Microphone Access", systemImage: "mic.slash")
                            .frame(maxWidth: .infinity, alignment: ThemeManager.drawsLines ? .center : .leading)
                    }
                    .buttonStyle(OWRowButtonStyle(urgent: ThemeManager.drawsLines))
                    Text("Required for built-in dictation")
                        .font(OWFont.caption())
                        .foregroundColor(OWColor.warn)
                } else {
                    let now = status
                    let colour = now.colour(recorder: dictationManager.recorderState.inOverlay,
                                            reading: dictationManager.ttsPlaying)
                    HStack(spacing: 8) {
                        Circle()
                            .fill(OWColor.token(colour))
                            .frame(width: 7, height: 7)
                            .shadow(color: OWColor.token(colour).opacity(0.5), radius: colour == \.warn || ThemeManager.drawsLines ? 0 : 3)
                            .owMark(width: 16, spacing: 8)
                        Text(now.label)
                            .font(OWFont.body(11))
                            .foregroundColor(OWColor.ink)
                        Spacer()
                        if dictationManager.interactionMode != .handsFree {
                            OWMenuPicker(selection: Binding(get: { selectedPTTKey },
                                                            set: { selectedPTTKey = $0; TriggerKey.choose($0) }),
                                         options: PTTKey.allCases.map { (id: $0, label: $0.label) })
                                .frame(width: OWListFace.width)
                        }
                    }
                    .owMarkedRow(spacing: 8)

                    if dictationManager.interactionMode == .handsFree {
                        HStack(spacing: 8) {
                            Image(systemName: "speaker.slash")
                                .font(.system(size: 11))
                                .foregroundColor(OWColor.inkSoft)
                                .owMark(width: 16, spacing: 8)
                            Text("Silence").font(OWFont.body(11))
                            Spacer()
                            OWMenuPicker(selection: $silenceThreshold,
                                         options: [3, 4, 5, 7, 10, 20].map { (id: $0, label: "\($0)s") })
                                .frame(width: OWListFace.width)
                                .onChange(of: silenceThreshold) { _, newValue in
                                    try? String(newValue).write(to: Paths.silenceThreshold, atomically: true, encoding: .utf8)
                                    dictationManager.recorder.silenceThresholdSeconds = TimeInterval(newValue)
                                }
                        }
                        .owMarkedRow(spacing: 8)

                        if !dictationManager.keywordDetector.permissionGranted {
                            Text("Hands-Free needs Speech Recognition. Grant it in General.")
                                .font(OWFont.caption())
                                .foregroundColor(OWColor.warn)
                        }
                        // On-device only: when Apple's model is missing, hands-free stays off
                        // and says how to get it — never a server fallback.
                        if let block = dictationManager.handsFreeBlock {
                            Text(block.explanation)
                                .font(OWFont.caption(11))
                                .foregroundColor(OWColor.warn)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            HStack(spacing: 8) {
                                Button("Open Keyboard Settings") {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .buttonStyle(OWRowButtonStyle())
                                Button("Check Again") { dictationManager.retryHandsFree() }
                                    .buttonStyle(OWRowButtonStyle())
                                Spacer()
                            }
                        }
                        if dictationManager.handsFreeNeedsMicrophone {
                            Text(MicrophoneInput.handsFreeWaits)
                                .font(OWFont.caption(11))
                                .foregroundColor(OWColor.warn)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if dictationManager.isCalibrating {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small).owMark(spacing: 6)
                                Text("Calibrating microphone…")
                                    .font(OWFont.caption())
                                    .foregroundColor(OWColor.warn)
                            }
                            .owMarkedRow(spacing: 6)
                        }
                        if dictationManager.ttsPlaying {
                            HStack(spacing: 6) {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 9))
                                    // The colour of a reply read aloud, as the overlay's wave has it.
                                    .foregroundColor(OWColor.token(OverlayWaveState.speaking.colour))
                                    .owMark(spacing: 6)
                                Text("Say \"hold on\" to interrupt the reply")
                                    .font(OWFont.caption())
                                    .foregroundColor(OWColor.inkSoft)
                            }
                            .owMarkedRow(spacing: 6)
                        }
                    }
                }

                // One control: OFF, or pick a style (which also shows the overlay).
                HStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .font(.system(size: 11))
                        .foregroundColor(overlay.isVisible ? OWColor.live : OWColor.inkFaint)
                        .owMark(width: 16, spacing: 8)
                    Text("Overlay").font(OWFont.body(11))
                    Spacer()
                    OWMenuPicker(
                        selection: Binding(
                            get: { overlay.isVisible ? overlayStyle.rawValue : "off" },
                            set: { newValue in
                                if newValue == "off" {
                                    overlay.hide()
                                } else {
                                    let style = OverlayStyle.parse(newValue)
                                    overlayStyle = style
                                    try? style.rawValue.write(to: Paths.overlayStyle, atomically: true, encoding: .utf8)
                                    TranscriptionOverlay.shared.analyzerStyle = style
                                    overlay.show()
                                }
                            }
                        ),
                        options: [
                            (id: "off", label: "Off"),
                            (id: OverlayStyle.wave.rawValue, label: "Wave"),
                            (id: OverlayStyle.ledBars.rawValue, label: "LED Bars"),
                            (id: OverlayStyle.graph.rawValue, label: "Graph"),
                            (id: OverlayStyle.curtain.rawValue, label: "Curtain"),
                        ]
                    )
                    .frame(width: OWListFace.width)
                }
                .owMarkedRow(spacing: 8)

                overlaySettings

                if let err = dictationManager.error {
                    InlineBadge(text: err, color: OWColor.danger)
                }
            }
        }
    }

    /// The overlay's face, whether it is out of sight at rest, and the dictations it keeps. A
    /// setting that does not apply now is dimmed and off, label and control only: its info icon
    /// stays reachable, since it says why.
    private var overlaySettings: some View {
        let off = !overlay.isVisible
        let keptNote = OverlayText.pinnedSettingNote(style: overlay.analyzerStyle)
        return VStack(alignment: .leading, spacing: ThemeManager.drawsLines ? 10 : 6) {
            HStack(spacing: 6) {
                Text(OverlayFace.settingLabel).font(OWFont.body(11)).dimmed(off)
                OWInfoTip(text: OverlayFace.explanation, subject: OverlayFace.settingLabel)
                Spacer()
                OWMenuPicker(
                    selection: Binding(
                        get: { overlay.face.rawValue },
                        set: { overlay.setFace(OverlayFace.parse($0)) }
                    ),
                    options: OverlayFace.allCases.map { (id: $0.rawValue, label: $0.label) }
                )
                .frame(width: OWListFace.width)
                .dimmed(off)
            }
            if !off, let note = overlay.face.filledNote(reduceTransparency: overlay.reducesTransparency) {
                overlayNote(note)
            }
            HStack(spacing: 6) {
                OWCheckbox(label: OverlayPresence.activeOnlyLabel, isOn: Binding(
                    get: { overlay.activeOnly },
                    set: { overlay.setActiveOnly($0) }
                ))
                .dimmed(off)
                OWInfoTip(text: OverlayPresence.activeOnlyExplanation, subject: OverlayPresence.activeOnlyLabel)
            }
            // The grip on the overlay sets the same, but it shows only under the
            // pointer and VoiceOver cannot drag it.
            HStack(spacing: 6) {
                Text(OverlayText.pinnedSettingLabel).font(OWFont.body(11)).dimmed(off || keptNote != nil)
                OWInfoTip(text: OverlayText.pinnedSettingExplanation, subject: OverlayText.pinnedSettingLabel)
                Spacer()
                OWMenuPicker(
                    selection: Binding(
                        get: { overlay.transcriptLines },
                        set: { overlay.setPinned($0) }
                    ),
                    options: (0...OverlayText.maxPinned).map { (id: $0, label: OverlayText.pinnedOption($0)) }
                )
                .frame(width: OWListFace.width)
                .dimmed(off || keptNote != nil)
            }
            if !off, let keptNote { overlayNote(keptNote) }
        }
        .owIndent(24)
    }

    /// A line under one of the overlay's settings, there only while it applies.
    private func overlayNote(_ text: String) -> some View {
        Text(text)
            .font(OWFont.caption())
            .foregroundColor(OWColor.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Language & vocabulary

    private var languageCard: some View {
        OWCard {
            VStack(alignment: .leading, spacing: 10) {
                OWCardHeader(title: "Language & vocabulary", icon: "character.book.closed",
                             help: "The language you dictate in, and a glossary of your own terms that transcripts are fuzzy-corrected against.")

                OWPickerRow(label: "Language", labelWidth: 74) {
                    OWSearchablePicker(
                        selection: $selectedLanguage,
                        sections: SettingsData.languageSections,
                        placeholder: "Search languages…",
                        emptyLabel: "Auto-detect"
                    )
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: selectedLanguage) { _, newValue in
                    // Auto-detect writes the literal sentinel rather than deleting the file.
                    // Deleting it used to mean "detect", but an absent file now means "never
                    // chose" and `migrateDefaultSTTLanguage()` fills it with `en` on the next
                    // launch — so removing it here would silently undo the user's choice.
                    try? newValue.write(to: Paths.sttLanguage, atomically: true, encoding: .utf8)
                }

                // "Translate to English" is NOT here: it swaps the whole speech model, so it
                // lives with the model rows in Settings → Advanced. While it is on, the
                // Language picker above is overridden (translate mode auto-detects) — hence
                // the note below rather than a silent contradiction between the two tabs.
                if dictationManager.translateToEnglish {
                    Text(dictationManager.translationDownload == .none
                         ? TranslationModelText.translating : TranslationModelText.notTranslatingYet)
                        .font(OWFont.caption(11))
                        .foregroundColor(OWColor.warn)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                OWInternalDivider()

                HStack(spacing: 8) {
                    Text("Custom vocabulary").font(OWFont.body(11))
                    Spacer()
                    let count = vocabulary.split(whereSeparator: \.isNewline)
                        .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
                    if count > 0 {
                        Text("\(count) term\(count == 1 ? "" : "s")")
                            .font(OWFont.value())
                            .foregroundColor(OWColor.value)
                    }
                    Button("Edit…") { VocabularyWindow.show() }
                        .buttonStyle(OWRowButtonStyle())
                }
            }
        }
    }

    // MARK: - App Focus

    private var appFocusCard: some View {
        OWCard {
            VStack(alignment: .leading, spacing: 10) {
                OWCardHeader(title: "App Focus", icon: "arrow.right.square",
                             help: "Optionally bring a target app to the front before inserting dictated text, press Enter for you, and hand focus back.")

                OWCheckbox(label: "Switch to a target app before typing", isOn: $autoFocusEnabled)
                    .onChange(of: autoFocusEnabled) { _, enabled in
                        if enabled {
                            if focusAppName.isEmpty {
                                focusAppName = focusSelection == "CUSTOM" ? customFocusApp : focusSelection
                            }
                            saveFocusApp()
                        } else {
                            try? FileManager.default.removeItem(at: Paths.autoFocusApp)
                        }
                    }

                if autoFocusEnabled {
                    OWInternalDivider()
                    VStack(alignment: .leading, spacing: 8) {
                        OWAppPicker(
                            selection: $focusSelection,
                            favorites: SettingsData.focusApps.filter { $0.id != "CUSTOM" }
                                .map { AppEntry(bundleID: $0.id, name: $0.label) },
                            installed: installedApps
                        ) { id in
                            if id == "CUSTOM" {
                                focusAppName = customFocusApp
                            } else if installedApps.contains(where: { $0.bundleID == id }) {
                                focusAppName = FocusTarget.tag(bundleID: id)
                            } else {
                                focusAppName = id
                            }
                            saveFocusApp()
                        }
                        .frame(maxWidth: .infinity)

                        if focusSelection == "CUSTOM" {
                            OWTextField(placeholder: "App name", text: $customFocusApp)
                                .onChange(of: customFocusApp) { _, newValue in
                                    focusAppName = newValue
                                    debouncedSaveFocusApp()
                                }
                            if FocusTarget.stored(customFocusApp) == nil {
                                Text(FocusTarget.customNameHint)
                                    .font(OWFont.caption())
                                    .foregroundColor(OWColor.warn)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        OWCheckbox(label: "Return to the previous app afterwards", isOn: $autoFocusReturn)
                            .onChange(of: autoFocusReturn) { _, enabled in
                                if enabled {
                                    try? "on".write(to: Paths.autoFocusReturn, atomically: true, encoding: .utf8)
                                } else {
                                    try? FileManager.default.removeItem(at: Paths.autoFocusReturn)
                                }
                            }
                    }
                }

                OWCheckbox(label: "Press Return after inserting text", isOn: $autoSubmit)
                    .onChange(of: autoSubmit) { _, enabled in
                        if enabled {
                            try? "on".write(to: Paths.autoSubmitFlag, atomically: true, encoding: .utf8)
                        } else {
                            do { try FileManager.default.removeItem(at: Paths.autoSubmitFlag) }
                            catch { NSLog("Failed to remove auto-submit flag: \(error)") }
                        }
                    }

                if let hint = automationHint {
                    Text(hint)
                        .font(OWFont.caption())
                        .foregroundColor(OWColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: - Helpers

    private var automationHint: String? {
        if autoFocusEnabled, FocusTarget.stored(focusAppName) != nil {
            var steps = ["focus target app", "insert text"]
            if autoSubmit { steps.append("press enter") }
            if autoFocusReturn { steps.append("return to previous") }
            return steps.joined(separator: ", ")
        }
        if autoSubmit { return "enter is auto-applied after text insertion" }
        return nil
    }

    private var status: DictationStatus {
        DictationStatus.current(
            recorder: dictationManager.recorderState.inOverlay,
            handsFreeOff: dictationManager.handsFreeBlock != nil || dictationManager.handsFreeNeedsMicrophone,
            calibrating: dictationManager.isCalibrating,
            playing: dictationManager.ttsPlaying,
            speechFailed: dictationManager.sttFailed,
            speechReady: dictationManager.sttModelReady,
            replyCanBeSpoken: dictationManager.speakArmed && !dictationManager.repliesMuted)
    }

    private func saveFocusApp() {
        guard autoFocusEnabled else { return }
        guard let target = FocusTarget.stored(focusAppName) else {
            try? FileManager.default.removeItem(at: Paths.autoFocusApp)
            return
        }
        try? target.write(to: Paths.autoFocusApp, atomically: true, encoding: .utf8)
        // Owner-only — the target app name is read by the local server.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: Paths.autoFocusApp.path)
    }

    private func debouncedSaveFocusApp() {
        saveDebounce?.cancel()
        let work = DispatchWorkItem { saveFocusApp() }
        saveDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func load() {
        // Re-read authorization so a grant made in System Settings appears without a
        // relaunch (the inline mic-grant button below depends on this being current).
        dictationManager.recorder.checkPermission()
        if dictationManager.interactionMode == .handsFree {
            dictationManager.keywordDetector.checkPermission()
            // A model added in System Settings since the block shows up without a click.
            // Only this reason: re-checking it opens nothing while the model is still missing.
            if dictationManager.handsFreeBlock == .onDeviceModelMissing {
                dictationManager.retryHandsFree()
            }
        }
        overlayStyle = OverlayStyle.parse(try? String(contentsOf: Paths.overlayStyle, encoding: .utf8))
        vocabulary = (try? String(contentsOf: Paths.sttVocabulary, encoding: .utf8)) ?? ""
        autoSubmit = FileManager.default.fileExists(atPath: Paths.autoSubmitFlag.path)
        autoFocusEnabled = FileManager.default.fileExists(atPath: Paths.autoFocusApp.path)
        autoFocusReturn = FileManager.default.fileExists(atPath: Paths.autoFocusReturn.path)

        if let savedStr = try? String(contentsOf: Paths.silenceThreshold, encoding: .utf8),
           let saved = Int(savedStr.trimmingCharacters(in: .whitespacesAndNewlines)) {
            silenceThreshold = saved
        }
        selectedPTTKey = TriggerKey.stored
        if let savedLang = try? String(contentsOf: Paths.sttLanguage, encoding: .utf8),
           !savedLang.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lang = savedLang.trimmingCharacters(in: .whitespacesAndNewlines)
            if SettingsData.languages.contains(where: { $0.id == lang }) { selectedLanguage = lang }
        }
        if installedApps.isEmpty {
            DispatchQueue.global(qos: .userInitiated).async {
                let apps = InstalledApps.all()
                DispatchQueue.main.async { installedApps = apps }
            }
        }
        if let saved = try? String(contentsOf: Paths.autoFocusApp, encoding: .utf8),
           !saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let value = saved.trimmingCharacters(in: .whitespacesAndNewlines)
            focusAppName = value
            switch FocusTarget.parse(value) {
            case .bundleID(let bid):
                focusSelection = bid
            case .name(let name):
                if SettingsData.focusApps.contains(where: { $0.id == name }) {
                    focusSelection = name
                } else {
                    focusSelection = "CUSTOM"
                    customFocusApp = name
                }
            }
        }
    }
}

private extension View {
    /// A label or a control whose setting does not apply now. Never around an info icon.
    func dimmed(_ on: Bool) -> some View {
        disabled(on).opacity(on ? 0.5 : 1)
    }
}
