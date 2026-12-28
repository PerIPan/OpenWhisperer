import Foundation
import OpenWhispererKit

/// The one "needs attention" list behind the menubar icon, the menu, and the tab Settings opens on.
func attentionItemFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("AttentionItem: \(label)") }
    }

    func items(accessibility: Bool = true, microphone: Bool = true, handsFree: Bool = false,
               recognition: Bool = true, speechFailed: Bool = false, translationMissing: Bool = false,
               block: HandsFreeBlock? = nil,
               noMicrophone: Bool = false, server: VoiceServerStatus = .running,
               voice: PocketModelState = .ready) -> [AttentionItem] {
        AttentionItem.current(accessibilityGranted: accessibility, microphoneGranted: microphone,
                              handsFree: handsFree, speechRecognitionGranted: recognition,
                              speechModelFailed: speechFailed, translationModelMissing: translationMissing,
                              handsFreeBlock: block,
                              handsFreeNeedsMicrophone: noMicrophone, server: server, voiceModel: voice)
    }
    func icon(_ attention: [AttentionItem], loading: Bool = false, muted: Bool = false,
              willSpeak: Bool = false) -> MenuBarIcon {
        MenuBarIcon.current(attention: attention, loading: loading, repliesMuted: muted, willSpeak: willSpeak)
    }

    check("nothing to do when all is well", items().isEmpty)
    let failedVoice = PocketModelState.failed(reason: "offline", retryAt: nil)
    let cases: [(String, [AttentionItem], [AttentionItem])] = [
        ("Accessibility missing", items(accessibility: false), [.accessibility]),
        ("Microphone missing", items(microphone: false), [.microphone]),
        ("Speech Recognition missing in Hands-Free", items(handsFree: true, recognition: false), [.speechRecognition]),
        ("speech model failed", items(speechFailed: true), [.speechModel]),
        ("translation model not downloaded", items(translationMissing: true), [.translationModel]),
        ("Hands-Free blocked", items(block: .onDeviceModelMissing), [.handsFree(.onDeviceModelMissing)]),
        ("Hands-Free without a microphone", items(handsFree: true, noMicrophone: true), [.handsFreeMicrophone]),
        ("voice server failed", items(server: .error), [.voiceServer]),
        ("voice model failed", items(voice: failedVoice), [.voiceModel]),
        ("voice model resting", items(voice: .resting(until: .distantFuture)), [.voiceModel]),
        ("voice model can't run", items(voice: .unavailable(reason: "x")), [.voiceModel]),
    ]
    for (label, got, expected) in cases {
        check("\(label): listed", got == expected)
        // Each one alone turns the icon, or the user never learns of it with the window closed.
        check("\(label): on the menubar icon", icon(got) == .attention)
        check("\(label): outranks the muted and will-speak icons",
              icon(got, muted: true, willSpeak: true) == .attention)
    }

    check("Speech Recognition is not asked for outside Hands-Free", items(recognition: false).isEmpty)

    // Hands-Free without a microphone: gone with the microphone's return or with the mode, and not
    // beside the permission, which is the thing to do first.
    check("a microphone that is back is no problem", items(handsFree: true, noMicrophone: false).isEmpty)
    check("another mode has no use for it", items(handsFree: false, noMicrophone: true).isEmpty)
    check("without the permission only the permission is named",
          items(microphone: false, handsFree: true, noMicrophone: true) == [.microphone])

    // On its way or off on purpose is not a problem.
    for voice in [PocketModelState.notStarted, .checking, .downloading(received: 1, total: 2)] {
        check("a voice model still loading is no problem (\(voice))", items(voice: voice).isEmpty)
    }
    check("a stopped or starting server is no problem",
          items(server: .stopped).isEmpty && items(server: .starting).isEmpty)

    // The tab each one opens has the way out: grants, Retry and Try Again are in General, the
    // port in Advanced, the Hands-Free steps in Dictation.
    check("first run's missing grant opens General", items(accessibility: false, server: .error).first?.tab == .general)
    check("a failed speech model opens General", AttentionItem.speechModel.tab == .general)
    check("a failed voice model opens General", AttentionItem.voiceModel.tab == .general)
    check("a taken port opens Advanced", AttentionItem.voiceServer.tab == .advanced)
    // Its checkbox and Retry are there, and General would only badge a tab that says nothing of it.
    check("a translation model that did not come opens Advanced",
          AttentionItem.translationModel.tab == .advanced && !AttentionItem.translationModel.isShownInGeneral)
    check("Hands-Free opens Dictation", AttentionItem.handsFree(.onDeviceModelMissing).tab == .dictation
            && AttentionItem.handsFreeMicrophone.tab == .dictation)
    check("General's badge leaves out Hands-Free and the translation model only",
          [AttentionItem.accessibility, .microphone, .speechRecognition, .speechModel, .voiceServer, .voiceModel].allSatisfy(\.isShownInGeneral)
            && !AttentionItem.handsFree(.onDeviceRecognitionFailing).isShownInGeneral
            && !AttentionItem.handsFreeMicrophone.isShownInGeneral)

    // The icon's order.
    check("a failure shows while another model still loads", icon([.speechModel], loading: true) == .attention)
    check("a missing grant waits for the hourglass", icon([.accessibility], loading: true) == .loading)
    check("loading", icon([], loading: true, muted: true) == .loading)
    check("muted outranks will-speak", icon([], muted: true, willSpeak: true) == .muted)
    check("will speak", icon([], willSpeak: true) == .willSpeak)
    check("idle", icon([]) == .idle)

    check("a missing Speech Recognition grant opens General and waits for the hourglass",
          AttentionItem.speechRecognition.tab == .general && icon([.speechRecognition], loading: true) == .loading)

    // What VoiceOver reads for the icon: the app and its state, never the symbol's own name.
    let words = MenuBarIcon.allCases.map(\.words)
    check("the icon's words name the app and then the state",
          words.allSatisfy { $0.hasPrefix("Open Whisperer, ") && $0.count > "Open Whisperer, ".count })
    check("each state of the icon has its own words and its own symbol",
          Set(words).count == words.count && Set(MenuBarIcon.allCases.map(\.symbol)).count == words.count)

    let titles = [AttentionItem.accessibility, .microphone, .speechRecognition, .speechModel, .translationModel, .voiceServer, .voiceModel,
                  .handsFreeMicrophone, .handsFree(.onDeviceModelMissing), .handsFree(.onDeviceRecognitionFailing)].map(\.menuTitle)
    check("menu titles are distinct", Set(titles).count == titles.count)
    check("menu titles end in an ellipsis: each opens Settings", titles.allSatisfy { $0.hasSuffix("…") })
    // "What does not work: why", with a colon.
    check("no menu title has a dash as punctuation", titles.allSatisfy { !$0.contains(" — ") && !$0.contains(" – ") && !$0.contains(" - ") })
    check("what broke is named before a colon",
          titles.filter { !$0.hasPrefix("Grant ") }.allSatisfy { $0.contains(" Off: ") || $0.contains(" Not Spoken: ") || $0.contains(" Not Translated: ") })

    return failures
}
