import AppKit
import OpenWhispererKit

/// A value that is too long for its list ends in "…", and no picture mode reports it: the pictures show what
/// one staged copy has chosen, and most of the longest values are not among them. So all of them are
/// measured here, in the face they are drawn in, against the room there is.
func valueWidthFailures() -> [String] {
    var failures: [String] = []
    let app = Hook.repoRoot.appendingPathComponent("app")
    let sources = swiftFiles(in: app.appendingPathComponent("Sources/OpenWhisperer"))
    func code(_ name: String) -> String { oneSpaced(sources.first { $0.name == name }?.code ?? "") }
    // The app's own measures, read where they stand, so that another width or size there is seen here.
    func number(after words: String, in name: String) -> CGFloat {
        let found = captures(NSRegularExpression.escapedPattern(for: words) + "([0-9.]+)", in: code(name))
        guard found.count == 1, let value = Double(found[0][0]) else {
            failures.append("\(name) must say \"\(words)…\" once: the room for a value is worked out from it")
            return 0
        }
        return CGFloat(value)
    }
    func hold(_ texts: [String], _ font: NSFont, in room: CGFloat, _ place: String) {
        for text in texts {
            let width = (text as NSString).size(withAttributes: [.font: font]).width
            if width > room {
                failures.append("\(place): \"\(text)\" is \(String(format: "%.1f", width)) pt wide and has \(String(format: "%.1f", room)), so it would be cut")
            }
        }
    }

    let size = (number(after: "static func value(_ size: CGFloat = ", in: "Theme.swift")
        * number(after: "static let scale: CGFloat = ", in: "Theme.swift")).rounded()
    let mono = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    /// In a closed list, beside the value: the padding at both ends, two gaps of 4, and the arrows with 7.5.
    let around = 2 * number(after: ".foregroundColor(OWColor.listArrows) } .padding(.horizontal, ", in: "SettingsControls.swift") + 15.5

    // The five lists of one width, all in Settings → Dictation.
    let hotkeys = code("HotkeyManager.swift").components(separatedBy: "enum PTTKey").last?.components(separatedBy: "var familyFlag").first ?? ""
    let keys = captures(#"case \.\w+: return "([^"]+)""#, in: hotkeys).map { $0[0] }
    let styles = captures(#"\(id: (?:"off"|OverlayStyle\.\w+\.rawValue), label: "([^"]+)"\)"#, in: code("DictationTab.swift")).map { $0[0] }
    if keys.count < 7 || styles.count < 5 { failures.append("only \(keys.count) trigger keys and \(styles.count) overlay styles found: their widths are not checked") }
    hold(keys + styles + ["20s"] + OverlayFace.allCases.map(\.label) + (0...OverlayText.maxPinned).map { OverlayText.pinnedOption($0) },
         mono, in: number(after: "static let width: CGFloat = ", in: "SettingsControls.swift") - around, "a short list in Settings → Dictation")

    // The lists that take the rest of their row, where a row is narrowest: in Settings, in a theme of lines.
    // Its label takes the widest place that a tab gives one, and a gap of 8.
    let tabs = ["GeneralTab.swift", "DictationTab.swift", "VoiceTab.swift", "AgentsTab.swift", "AdvancedTab.swift"]
    let labels = tabs.flatMap { captures(#"\blabelWidth: ([0-9.]+)"#, in: code($0)) }.compactMap { Double($0[0]) }
    if labels.count < 8 { failures.append("only \(labels.count) rows with a list found in Settings: their widths are not checked") }
    let row = number(after: "static let contentWidth: CGFloat = ", in: "SettingsView.swift") - number(after: "static let textEdge: CGFloat = ", in: "OWLines.swift")
        - number(after: "static let trailing: CGFloat = ", in: "OWLines.swift") - CGFloat(labels.max() ?? 0) - 8 - around
    let texts = code("SettingsData.swift")
    let noPersona = captures(#"return "(Automatic \([^"\\]+\))""#, in: texts).map { $0[0] }
    let named = captures(#"\("[^"]+", "([^"]+)"\)"#, in: texts).map { $0[0] }
    if noPersona.isEmpty || named.count < 20 { failures.append("SettingsData's labels were not found: their widths are not checked") }
    let modes = captures(#"case \.\w+: return "([^"]+)""#, in: code("InteractionMode.swift").components(separatedBy: "var label: String {").last?
        .components(separatedBy: " var ").first ?? "").map { $0[0] }
    // What a list says while nothing is chosen: "Auto-detect", "Select voice…".
    let empty = Set(sources.flatMap { captures(#"\bemptyLabel: "([^"]+)""#, in: $0.code) }.map { $0[0] })
    if modes.count != 3 || empty.count < 2 { failures.append("\(modes.count) modes and \(empty.count) words for an empty list found: their widths are not checked") }
    hold(noPersona + named + modes + empty.sorted() + (VoicePersona.automaticPersonas + VoicePersona.overrideOnlyPersonas).map { "Automatic (\($0.name))" }
         + STTLanguages.all.map(\.name) + OWTheme.allCases.map(\.label), mono, in: row, "a list in Settings")
    // The play button and its gap stand beside the voice.
    hold(TTSVoiceRegistry.groups.flatMap { group in group.voices.map { "\(group.name) · \($0.name) (\($0.gender))" } },
         mono, in: row - 28, "the list of voices")
    hold(["1.15×"], mono, in: number(after: ".foregroundColor(OWColor.value) .frame(width: ", in: "VoiceTab.swift"), "the volume's number")

    // The word on the overlay's badge, beside its sign, with 4 pt before it and 6 behind.
    let file = app.appendingPathComponent("Resources/HankenGrotesk-wght.ttf")
    let faces = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor] ?? []
    guard let regular = faces.first(where: { CTFontDescriptorCopyAttribute($0, kCTFontStyleNameAttribute) as? String == "Regular" }) else {
        return failures + ["Hanken Grotesk's regular weight was not found: the overlay's words are not checked"]
    }
    hold(OverlayBadge.allCases.map(\.word), CTFontCreateWithFontDescriptor(regular, 11, nil) as NSFont,
         in: number(after: "static let badgeSlotWide: CGFloat = ", in: "TranscriptionOverlay.swift")
            - number(after: "static let badgeSize: CGFloat = ", in: "TranscriptionOverlay.swift") - 10, "the overlay's badge")
    return failures
}
