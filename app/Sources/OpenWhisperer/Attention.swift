import OpenWhispererKit

extension AttentionItem {
    /// What needs the user right now. The caller must observe the three objects to stay current;
    /// `AppDelegate` passes the two grants kept in objects inside `dictation` on to it. `voice` is the
    /// selected voice's id, for a caller that has it: else it is read from its file.
    static func current(dictation: DictationManager, server: ServerManager,
                        accessibility: AccessibilityManager, voice: String? = nil) -> [AttentionItem] {
        current(accessibilityGranted: accessibility.isGranted,
                microphoneGranted: dictation.recorder.micPermission,
                handsFree: dictation.interactionMode == .handsFree,
                speechRecognitionGranted: dictation.keywordDetector.permissionGranted,
                speechModelFailed: dictation.sttFailed,
                translationModelMissing: dictation.translationDownload == .failed,
                handsFreeBlock: dictation.handsFreeBlock,
                handsFreeNeedsMicrophone: dictation.handsFreeNeedsMicrophone,
                server: server.status,
                voiceModel: server.voiceState(for: voice))
    }

    /// The Settings tab this item opens.
    var settingsTab: SettingsTab { SettingsTab(rawValue: tab.rawValue) ?? .general }
}

extension SetupModels {
    /// What loads and what went wrong right now, of the voice with this id (the selected one's when
    /// nil). The caller must observe both objects to stay current.
    static func current(dictation: DictationManager, server: ServerManager, voice: String? = nil) -> SetupModels {
        let voice = voice ?? server.selectedVoice.id
        return SetupModels(
            speechFailed: dictation.sttFailed, speechReady: dictation.sttModelReady, speechLine: dictation.sttStatus,
            translation: dictation.translationDownload,
            server: server.status, serverFailure: server.lastError,
            voice: server.voiceState(for: voice), voiceLine: server.voiceStatusLine(for: voice))
    }
}
