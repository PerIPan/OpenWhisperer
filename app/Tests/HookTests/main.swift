import Foundation

/// Plain-executable runner for the bash-hook integration tests (CLT has no XCTest/Testing module).
/// Swift port of the deleted pytest suite. Run with: `swift run HookTests` (exits non-zero on any
/// failure). Aggregates every check group and reports all failures.
var failures: [String] = []
failures += voiceContextFailures()
failures += agyPreInvocationFailures()
failures += voiceLanguageParityFailures()
failures += voicePersonaParityFailures()
failures += piNudgeParityFailures()
failures += readmeVersionFailures()
failures += pocketVoiceParityFailures()
failures += handsFreeOnDeviceFailures()
failures += handsFreeResumeFailures()
failures += dictationInsertFailures()
failures += dictationCaptureFailures()
failures += dictationOutcomeFailures()
failures += transcriptLogFailures()
failures += speechModelLoadFailures()
failures += translationDownloadFailures()
failures += voiceIDParityFailures()
failures += piSpeakToolFailures()
failures += piTurnFailures()
failures += sdkSelectFailures()
failures += speakScriptFailures()
failures += ttsServerTimeoutFailures()
failures += wavQueueFailures()
failures += serverDeathFailures()
failures += integrationSourceFailures()
failures += browserRefusalFailures()
failures += eventStreamFailures()
failures += playbackEngineFailures()
failures += stopOneTextFailures()
failures += sealCheckedAgainFailures()
failures += wordlessLineFailures()
failures += languageDetectionWarmFailures()
failures += replyPauseFailures()
failures += deleteModelsFailures()
failures += voiceRestEndFailures()
failures += overlayLinesFailures()
failures += appWindowFailures()
failures += menuBarFailures()
failures += pictureModeFailures()
failures += overlayWindowFailures()
failures += overlayWaveFailures()
failures += speakerLineFailures()
failures += callerNameFailures()
failures += defaultModeFailures()
failures += overlayInfoTipFailures()
failures += jqBundleFailures()
failures += bundledLicencesFailures()
failures += appWordsFailures()

if failures.isEmpty {
    print("✅ HookTests: all checks passed")
} else {
    for f in failures {
        FileHandle.standardError.write(Data(("❌ " + f + "\n").utf8))
    }
    FileHandle.standardError.write(Data("\n\(failures.count) check(s) failed\n".utf8))
    exit(1)
}
