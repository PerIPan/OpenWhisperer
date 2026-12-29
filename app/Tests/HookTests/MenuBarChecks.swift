import Foundation
import OpenWhispererKit

/// The menubar item: its icon, its menu, and the shortcuts of the app's windows. None of it can be
/// seen on the build Mac, and a scratch program is needed to try it, so the source is checked. The
/// words and the decisions are in Kit and tested there.
func menuBarFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    func code(_ name: String) -> String {
        (try? String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)).map(swiftCodeOnly) ?? ""
    }
    let app = code("OpenWhispererApp.swift")

    // MARK: The icon

    // VoiceOver takes the name of the menubar item from the image, and from nothing SwiftUI sets.
    if app.contains("Image(systemName:") || !app.contains("icon.image\n") {
        failures.append("MenuBarStatusIcon must show MenuBarIcon.image: the bare symbol is read as \"Duration\" or \"Warning\" by VoiceOver")
    }
    let image = code("MenuBarIconImage.swift")
    if !image.contains("NSImage(systemSymbolName: icon.symbol, accessibilityDescription: icon.words)")
        || !image.contains("private static let images: [MenuBarIcon: NSImage]") {
        failures.append("MenuBarIcon.image must be made once for each state, from its symbol and with its words")
    }

    // MARK: The menu

    // The hourglass and its line come from one list, or one shows without the other.
    if !app.contains("let loading = !SetupModels.current(dictation: dictation, server: server, voice: voice).working.isEmpty")
        || app.range(of: #"if let loading = SetupModels\.current\(dictation: dictation, server: server, voice: voice\)\.menuLine \{\s*Text\(loading\)"#,
                     options: .regularExpression) == nil {
        failures.append("the icon's hourglass and the menu's first line must both come from SetupModels.current")
    }
    // The menu is worked out at each change of the app's state: nothing in it may run by itself, and
    // the selected voice is the only file it reads, once.
    for word in ["Timer", "TimelineView", ".task", ".onReceive", "contentsOf", "fileExists", "voiceStatusLine", "voiceState("]
    where app.contains(word) {
        failures.append("OpenWhispererApp.swift has \(word): the menu and its icon run nothing and read no file but the selected voice")
    }
    if app.components(separatedBy: "server.selectedVoice").count - 1 != 2 {
        failures.append("the menu and the icon must each read the selected voice once and pass it on")
    }

    // The item names the overlay as it is set, or its checkmark reads as a fault at rest.
    if !app.contains("Toggle(OverlayPresence.menuTitle(activeOnly: overlay.activeOnly), isOn:") {
        failures.append("the overlay's menu item must take its title from OverlayPresence.menuTitle(activeOnly:)")
    }

    // The README lists the menu from top to bottom, by the names it shows. The two lines whose
    // words change with what they are about are described there.
    let menu = app.range(of: "struct MenuBarMenu").flatMap { start in
        app.range(of: "struct MenuBarStatusIcon", range: start.upperBound..<app.endIndex).map { app[start.lowerBound..<$0.lowerBound] }
    }.map(String.init) ?? ""
    let described = ["Text(loading)": "What still loads", "Button(release.menuTitle)": "**Update Available**",
                     "Button(item.menuTitle)": "What needs attention", "Toggle(OverlayPresence.menuTitle(": "**Show Overlay**"]
    let shown = captures(#"((?:Button|Toggle|Menu)\("[^"]+"|Text\(loading\)|Button\(release\.menuTitle\)|Button\(item\.menuTitle\)|Toggle\(OverlayPresence\.menuTitle\()"#, in: menu)
        .map { $0[0] }.map { found in described[found] ?? "**\(found.components(separatedBy: "\"")[1])**" }
        .filter { $0 != "**Clear**" }   // inside Recent Dictations
    let readme = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("README.md"), encoding: .utf8)) ?? ""
    let listed = readme.components(separatedBy: "A click on the icon in the menu bar opens a menu. From top to bottom:\n").dropFirst().first?
        .components(separatedBy: "\n\n")[0].components(separatedBy: "\n") ?? []
    if shown.count < 11 || shown.count != listed.count || !zip(shown, listed).allSatisfy({ $1.hasPrefix("- " + $0) }) {
        failures.append("README.md must list the menu's items in the menu's order, by the names it shows: \(shown), found \(listed)")
    }
    // And what each picture of the icon means, in the order in which one hides the other.
    let pictures = readme.components(separatedBy: "The icon shows one state at a time. The first of these that is true:\n").dropFirst().first?
        .components(separatedBy: "\n\n")[0].components(separatedBy: "\n") ?? []
    let names = ["Warning triangle", "Hourglass", "Slashed speaker", "Speaker", "Waveform"]
    if names.count != MenuBarIcon.allCases.count || pictures.count != names.count
        || !zip(names, pictures).allSatisfy({ $1.hasPrefix("- **\($0)**: ") }) {
        failures.append("README.md must say what each state of the icon means, in MenuBarIcon's order: \(names), found \(pictures)")
    }

    // MARK: Settings → Dictation says the same

    // Through 2.2.1 it read "Ready" under an hourglass, and named no missing microphone.
    let dictationTab = code("Settings/DictationTab.swift")
    for flag in ["speechFailed: dictationManager.sttFailed,", "speechReady: dictationManager.sttModelReady,",
                 "handsFreeOff: dictationManager.handsFreeBlock != nil || dictationManager.handsFreeNeedsMicrophone,"]
    where !dictationTab.contains(flag) {
        failures.append("the state line of Settings → Dictation must follow the app (\(flag))")
    }
    // Words and dot are the overlay's: through 2.2.1 the dot was green for listening and gold for speaking.
    let line = ["DictationStatus.current( recorder: dictationManager.recorderState.inOverlay,",
                "let colour = now.colour(recorder: dictationManager.recorderState.inOverlay, reading: dictationManager.ttsPlaying) "
                    + "HStack(spacing: 8) { Circle() .fill(OWColor.token(colour))"]
    for part in line where !oneSpaced(dictationTab).contains(part) {
        failures.append("the state line of Settings → Dictation must take its words and its dot's colour from DictationStatus, for the state the overlay has (\(part))")
    }
    // The speaker beside "hold on" stands for a reply that is read: gold would say "listening" there.
    if !oneSpaced(dictationTab).contains(#"Image(systemName: "speaker.wave.2.fill") .font(.system(size: 9)) .foregroundColor(OWColor.token(OverlayWaveState.speaking.colour))"#) {
        failures.append("the speaker sign of Settings → Dictation must have the colour of a reply read aloud (OverlayWaveState.speaking.colour), as the overlay's wave has")
    }
    if dictationTab.range(of: #"if dictationManager\.handsFreeNeedsMicrophone \{\s*Text\(MicrophoneInput\.handsFreeWaits\)"#,
                          options: .regularExpression) == nil {
        failures.append("Settings → Dictation must say that Hands-Free waits for a microphone: the menu's item leads there")
    }

    // MARK: The speaker

    let arming = functionBody(named: "refreshSpeakArmed", in: code("DictationManager.swift")) ?? ""
    if arming.range(of: #"let armed = waiting && VoiceTurns\.replyCanBeSpoken\(\s*serverRuns: voiceServerRuns\(\),\s*responseMode: try\? String\(contentsOf: Paths\.ttsResponseMode"#,
                    options: .regularExpression) == nil
        || !code("AppDelegate.swift").contains("dictationManager.voiceServerRuns = { [weak self] in self?.serverManager.status == .running }") {
        failures.append("refreshSpeakArmed() must light the speaker only while the voice server runs and the replies can be spoken (VoiceTurns.replyCanBeSpoken)")
    }
    // The server may start and the setting may change while a dictation waits: it is looked at again
    // until the dictation is claimed or old, not only while the speaker is lit.
    if !arming.contains("if waiting, speakArmedTimer == nil {") || !arming.contains("} else if !waiting {") {
        failures.append("refreshSpeakArmed() must look again for as long as a dictation waits")
    }

    // MARK: The windows' shortcuts

    // Without `.commands` the app's main menu has neither, and both keys do nothing in its windows.
    let commands = code("AppCommands.swift")
    if !app.contains(".commands { AppCommands { SettingsWindow.show(appDelegate: appDelegate) } }") {
        failures.append("OpenWhispererApp must add AppCommands to its scene, opening Settings as the menu does")
    }
    // As the red button does. close() would leave out windowShouldClose, and a window that has no
    // red button (the overlay, a question) must stay.
    if commands.range(of: #"Button\("Close"\) \{ NSApp\.keyWindow\?\.performClose\(nil\) \}\s*\.keyboardShortcut\("w", modifiers: \.command\)"#,
                      options: .regularExpression) == nil {
        failures.append("Command-W must send performClose to the key window")
    }
    // A File menu brings AppKit's own Close All (Option-Command-W), which may take the overlay too.
    if commands.components(separatedBy: "CommandGroup(").count - 1 != 1 || !commands.contains("CommandGroup(replacing: .appSettings)")
        || commands.contains("CommandMenu") {
        failures.append("AppCommands must keep to the app's own menu (.appSettings)")
    }

    // MARK: The tab Settings opens on

    // An open window keeps its tab unless something needs the user.
    let settings = code("Settings/SettingsWindow.swift")
    if !settings.contains("if let tab { existing.selection?.tab = tab }")
        || !settings.contains("show(tab: first?.settingsTab, appDelegate: appDelegate)")
        || app.components(separatedBy: "SettingsWindow.show(appDelegate: appDelegate)").count - 1 != 2
        || !code("AppDelegate.swift").contains("SettingsWindow.show(appDelegate: self)") {
        failures.append("Settings…, Command-comma and opening the app again must keep the tab of an open Settings window unless something needs the user")
    }

    // MARK: Translate to English

    // One way in and out: the consent before a download of about a gigabyte is in TranslateToggle.
    let toggle = code("TranslateToggle.swift")
    if !toggle.contains("alert.messageText = TranslationModelText.question") || !toggle.contains("alert.informativeText = TranslationModelText.explanation")
        || !code("Settings/AdvancedTab.swift").contains("return TranslationModelText.gettingReady") {
        failures.append("the question before the translation model's download and Settings → Advanced must say TranslationModelText's words")
    }
    let general = code("Settings/GeneralTab.swift")
    if general.range(of: #"if dictationManager\.sttFailed \{[\s\S]*if dictationManager\.translateToEnglish \{\s*Text\(TranslationModelText\.failedNote\)[\s\S]*Button\(action: \{ TranslateToggle\.request\(false, on: dictationManager\) \}\)[\s\S]*dictationManager\.retrySTT\(\)"#,
                     options: .regularExpression) == nil {
        failures.append("General's banner of a failed speech model must offer to switch off Translate to English while it is on")
    }
    let writers = ["DictationManager.swift", "TranslateToggle.swift"]
    for name in ["OpenWhispererApp.swift", "Settings/AdvancedTab.swift", "Settings/GeneralTab.swift"] where code(name).contains("setTranslate(") {
        failures.append("\(name) must switch translation with TranslateToggle.request: \(writers) alone call setTranslate")
    }

    // MARK: Hands-Free without a microphone

    // It comes and goes by itself, so the value the list reads must publish its changes.
    let dictation = code("DictationManager.swift")
    if !dictation.contains("@Published private var handsFreeWait: HandsFreeWait?")
        || !dictation.contains("var handsFreeNeedsMicrophone: Bool { handsFreeWait == .microphone }")
        || !code("Attention.swift").contains("handsFreeNeedsMicrophone: dictation.handsFreeNeedsMicrophone,") {
        failures.append("Hands-Free that waits for a microphone must reach AttentionItem, from a published value")
    }
    return failures
}
