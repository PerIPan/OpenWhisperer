import Foundation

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
