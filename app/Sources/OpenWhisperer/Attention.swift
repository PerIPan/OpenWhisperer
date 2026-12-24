import OpenWhispererKit

extension AttentionItem {
    /// What needs the user right now. The caller must observe the three objects to stay current;
    /// `AppDelegate` passes the two grants kept in objects inside `dictation` on to it.
    static func current(dictation: DictationManager, server: ServerManager,
                        accessibility: AccessibilityManager) -> [AttentionItem] {
        current(accessibilityGranted: accessibility.isGranted,
                microphoneGranted: dictation.recorder.micPermission,
                handsFree: dictation.interactionMode == .handsFree,
                speechRecognitionGranted: dictation.keywordDetector.permissionGranted,
                speechModelFailed: dictation.sttFailed,
                handsFreeBlock: dictation.handsFreeBlock,
                server: server.status,
                voiceModel: server.voiceState())
    }

    /// The Settings tab this item opens.
    var settingsTab: SettingsTab { SettingsTab(rawValue: tab.rawValue) ?? .general }
}
