import Foundation

/// Something that needs the user before the app works in full. One list, `current(…)`, feeds the
/// menubar icon, the menubar menu, the tab Settings opens on and the badge on its General tab.
/// Through 2.1.1 each had its own test, and a failed speech model or voice server showed in none.
public enum AttentionItem: Equatable, Sendable {
    case accessibility
    case microphone
    case speechRecognition
    case speechModel
    /// "Translate to English" is on and its model could not be downloaded. Dictation works, with the
    /// normal model.
    case translationModel
    case handsFree(HandsFreeBlock)
    /// Hands-Free is the mode, the microphone is allowed, and none works: unplugged, or it can't be
    /// opened. The other modes say so at the next press; here nobody presses anything.
    case handsFreeMicrophone
    case voiceServer
    case voiceModel

    /// The Settings tab with the way out. Raw values are `SettingsTab`'s.
    public enum Tab: String, Sendable { case general, dictation, advanced }

    /// Everything that needs the user now, what stops dictation first. Speech Recognition counts
    /// in Hands-Free only: no other mode asks for it.
    public static func current(accessibilityGranted: Bool, microphoneGranted: Bool,
                               handsFree: Bool, speechRecognitionGranted: Bool, speechModelFailed: Bool,
                               translationModelMissing: Bool,
                               handsFreeBlock: HandsFreeBlock?, handsFreeNeedsMicrophone: Bool,
                               server: VoiceServerStatus,
                               voiceModel: PocketModelState) -> [AttentionItem] {
        var items: [AttentionItem] = []
        if !accessibilityGranted { items.append(.accessibility) }
        if !microphoneGranted { items.append(.microphone) }
        if handsFree, !speechRecognitionGranted { items.append(.speechRecognition) }
        if speechModelFailed { items.append(.speechModel) }
        if translationModelMissing { items.append(.translationModel) }
        if let handsFreeBlock { items.append(.handsFree(handsFreeBlock)) }
        // Without the permission there is one thing to do, and the item above names it.
        if handsFree, handsFreeNeedsMicrophone, microphoneGranted { items.append(.handsFreeMicrophone) }
        if server == .error { items.append(.voiceServer) }
        if voiceModel.isProblem { items.append(.voiceModel) }
        return items
    }

    public var tab: Tab {
        switch self {
        case .accessibility, .microphone, .speechRecognition, .speechModel, .voiceModel: return .general
        case .handsFree, .handsFreeMicrophone: return .dictation
        case .voiceServer, .translationModel: return .advanced
        }
    }

    /// Whether Settings → General says so: every item but Hands-Free, which only Dictation shows,
    /// and the translation model, whose checkbox is in Advanced.
    public var isShownInGeneral: Bool {
        switch self {
        case .handsFree, .handsFreeMicrophone, .translationModel: return false
        case .accessibility, .microphone, .speechRecognition, .speechModel, .voiceServer, .voiceModel: return true
        }
    }

    /// A grant the user has not given yet, as opposed to something that broke.
    public var isPermission: Bool {
        switch self {
        case .accessibility, .microphone, .speechRecognition: return true
        case .speechModel, .translationModel, .handsFree, .handsFreeMicrophone, .voiceServer, .voiceModel: return false
        }
    }

    /// The menubar item; it opens Settings on `tab`.
    public var menuTitle: String {
        switch self {
        case .accessibility: return "Grant Accessibility Access…"
        case .microphone: return "Grant Microphone Access…"
        case .speechRecognition: return "Grant Speech Recognition Access…"
        case .speechModel: return "Dictation Off: Speech Model Failed to Load…"
        case .translationModel: return "Dictation Not Translated: Model Not Downloaded…"
        case .handsFree(let block): return block.menuTitle
        case .handsFreeMicrophone: return "Hands-Free Off: No Working Microphone…"
        case .voiceServer: return "Replies Not Spoken: Voice Server Not Running…"
        case .voiceModel: return "Replies Not Spoken: Voice Model Not Working…"
        }
    }
}

/// What the menubar icon shows.
public enum MenuBarIcon: Hashable, CaseIterable, Sendable {
    case loading, attention, muted, willSpeak, idle

    /// Something broken shows even while another model still loads; a missing permission waits
    /// for the hourglass, as it always did on first launch.
    public static func current(attention: [AttentionItem], loading: Bool,
                               repliesMuted: Bool, willSpeak: Bool) -> MenuBarIcon {
        if attention.contains(where: { !$0.isPermission }) { return .attention }
        if loading { return .loading }
        if !attention.isEmpty { return .attention }
        // Muted outranks the will-speak speaker: nothing will be spoken, so don't promise it.
        if repliesMuted { return .muted }
        return willSpeak ? .willSpeak : .idle
    }

    /// The SF Symbol.
    public var symbol: String {
        switch self {
        case .loading: return "hourglass"
        case .attention: return "exclamationmark.triangle"
        case .muted: return "speaker.slash"
        case .willSpeak: return "speaker.wave.2"
        case .idle: return "waveform"
        }
    }

    /// What VoiceOver reads: the app's name and the state. Through 2.2.1 it read the symbol's own
    /// name, "Duration" for the hourglass and "Warning" for the triangle.
    public var words: String {
        switch self {
        case .loading: return "Open Whisperer, loading"
        case .attention: return "Open Whisperer, something needs you"
        case .muted: return "Open Whisperer, spoken replies are muted"
        case .willSpeak: return "Open Whisperer, the next reply can be spoken"
        case .idle: return "Open Whisperer, ready"
        }
    }
}
