import Foundation

/// Plain-executable test runner for OpenWhispererKit (CLT has no XCTest/Testing module).
/// Aggregates every check-group's failures and exits non-zero if any fail.
@main
struct KitTestRunner {
    static func main() {
        var failures: [String] = []
        failures += submitTriggerFailures()
        failures += speechGateFailures()
        failures += speechChunksFailures()
        failures += pcmConversionFailures()
        failures += voiceSignalFailures()
        failures += voiceTurnsFailures()
        failures += agentConfigFileFailures()
        failures += hookCommandFailures()
        failures += agentSetupFailures()
        failures += whisperHubFailures()
        failures += voiceMigrationFailures()
        failures += sentenceSplitterFailures()
        failures += appFilterFailures()
        failures += focusTargetFailures()
        failures += autoFocusResolutionFailures()
        failures += mcpServerFailures()
        failures += loopbackRequestFailures()
        failures += integrationFailures()
        failures += playbackLedgerFailures()
        failures += replyQueueFailures()
        failures += stateReportFailures()
        failures += ttsVolumeFailures()
        failures += ttsVoiceRegistryFailures()
        failures += ttsVoiceRouterFailures()
        failures += ttsLanguageFollowFailures()
        failures += voicePersonaFailures()
        failures += firstRunPaneFailures()
        failures += owThemeFailures()
        failures += voiceServerStatusFailures()
        failures += attentionItemFailures()
        failures += setupModelsFailures()
        failures += transcriptHistoryBufferFailures()
        failures += spectrumBandsFailures()
        failures += dotMatrixFailures()
        failures += overlayStyleFailures()
        failures += diagLogTrimFailures()
        failures += axInsertionCheckFailures()
        failures += dictationDeliveryFailures()
        failures += deliveryRouteFailures()
        failures += typedTextFailures()
        failures += microphoneInputFailures()
        failures += peakHoldFailures()
        failures += overlaySizeFailures()
        failures += overlayPresenceFailures()
        failures += waveLevelsFailures()
        failures += vocabularyCorrectorFailures()
        failures += vocabularyPromptFailures()
        failures += disfluencyFilterFailures()
        failures += sttLanguageFailures()
        failures += sttModelChoiceFailures()
        failures += pickerSearchFailures()
        failures += ttsSampleTextFailures()
        failures += hooksJSONFailures()
        failures += codexConfigTOMLFailures()
        failures += hotkeyStateMachineFailures()
        failures += holdTimingFailures()
        failures += transcriptionBudgetFailures()
        failures += ttsPortFailures()
        failures += updateCheckFailures()
        failures += pocketFailures()
        failures += handsFreeKeywordsFailures()
        failures += pocketReadinessFailures()
        failures += piExtensionCopyFailures()
        failures += oldVoiceFilesFailures()

        if failures.isEmpty {
            print("✅ OpenWhispererKit: all checks passed")
        } else {
            for f in failures {
                FileHandle.standardError.write(Data(("❌ " + f + "\n").utf8))
            }
            FileHandle.standardError.write(Data("\n\(failures.count) check(s) failed\n".utf8))
            exit(1)
        }
    }
}
