import Foundation

/// The files of the translation model come while the normal speech model goes on working, and only
/// then does the one make room for the other (`TranslationDownload`, Kit). What is decided when, and
/// the words, are tested there. Here the source is held to the order: no speech model can be loaded on
/// the Mac this is built on.
func translationDownloadFailures() -> [String] {
    var failures: [String] = []
    func code(_ file: String) -> String {
        let path = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/\(file)")
        guard let text = try? String(contentsOf: path, encoding: .utf8) else {
            failures.append("\(file) could not be read")
            return ""
        }
        return swiftCodeOnly(text)
    }
    func body(_ function: String, in code: String) -> String {
        guard let body = functionBody(named: function, in: code) else {
            failures.append("func \(function)() not found")
            return ""
        }
        return body
    }
    /// Whether these stand in `text` one after the other.
    func inOrder(_ steps: [String], in text: String) -> Bool {
        var from = text.startIndex
        for step in steps {
            guard let found = text.range(of: step, range: from..<text.endIndex) else { return false }
            from = found.upperBound
        }
        return true
    }

    // MARK: The order

    let dictation = code("DictationManager.swift")
    // Where the normal model is still in use, or a second download runs, the swap has to wait. From
    // the look at the dictation under way to the new flags nothing may be awaited, or a dictation
    // that starts in between asks for the normal model after it is gone.
    let fetch = body("fetchTranslationModel", in: dictation)
    if !inOrder(["await earlier?.value", "try await SpeechTranscriber.download(.translating)", "} catch {",
                 "while let dictation = self?.activeTranscribeTask, !dictation.isCancelled { await dictation.value }",
                 "guard !Task.isCancelled, let self else { return }", "self.translationDownload = .none",
                 "self.sttModelReady = false", "self.prepareSTT()"], in: fetch) {
        failures.append("fetchTranslationModel() must wait for an earlier download, fetch the files, let the dictation under way end, and only then load the model in the normal one's place")
    }
    if let swap = fetch.range(of: "guard !Task.isCancelled, let self else { return }", options: .backwards),
       fetch[swap.upperBound...].contains("await ") {
        failures.append("fetchTranslationModel() must change the flags and ask for the model in one step on the main thread")
    }
    if !inOrder(["} catch {", "guard !Task.isCancelled, let self else { return }", "self.translationDownload = .failed",
                 "TranslationModelText.notDownloaded(error)", "self.sttStatus = message", "self.showProblem(message)", "return"], in: fetch) {
        failures.append("fetchTranslationModel() must say why the files did not come, in the status and in the overlay, and leave the normal model alone")
    }
    // It only fetches: the actor's model is not its business. And a part of the model is no model.
    let download = body("download", in: code("SpeechTranscriber.swift"))
    if !download.contains("guard isModelCached(choice) else { throw") || download.contains("prepare(") || download.contains("whisperKit") {
        failures.append("SpeechTranscriber.download() must fetch files only, and fail while the model is not whole on disk")
    }
    // Cancelled between two files, WhisperKit can end the app, or fetch the next file with nobody to
    // wait for it. So the cancel only raises a flag, the download stops itself from its own report
    // (`DownloadStop`), and the call returns when nothing writes any more: the next one goes on in
    // the same file.
    let steps = download.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    if !inOrder(["let fetch = Task { _ = try await WhisperKit.download(", "progressCallback: { report in",
                 "if stop.withLock({ $0.isDue(finishedFiles: report.completedUnitCount, fraction: report.fractionCompleted) }) { withUnsafeCurrentTask { $0?.cancel() } }",
                 "await withTaskCancellationHandler { await fetch.result } onCancel: { stop.withLock { $0.ask() } }",
                 "await Task { while files.areBeingWritten { ", "try result.get()", "guard isModelCached(choice)"], in: steps)
        || steps.contains("fetch.cancel()") {
        failures.append("SpeechTranscriber.download() must stop WhisperKit only from its own report, while a file's bytes arrive, and return when nothing writes into the files any more")
    }
    // Before the download, and nowhere else: only here is it certain that no other one writes. A file
    // left at its full size makes every later download fail.
    if !inOrder(["files.makeResumable()", "let fetch = Task {"], in: steps) {
        failures.append("SpeechTranscriber.download() must make the unfinished files resumable before it begins (ModelDownloadFiles.makeResumable)")
    }
    // The downloader's own fraction counts files, not bytes: it almost stood still for minutes.
    if !steps.contains("progress(choice.downloadedFraction( bytesHere: files.bytesHere, isOver: report.completedUnitCount >= report.totalUnitCount))")
        || steps.contains("progress(report.fractionCompleted)") {
        failures.append("SpeechTranscriber.download() must report the bytes that are here (STTModelChoice.downloadedFraction), not WhisperKit's count of files")
    }
    let downloads = swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
        .reduce(0) { $0 + $1.code.components(separatedBy: "WhisperKit.download(").count - 1 }
    if downloads != 1 {
        failures.append("WhisperKit.download( is called \(downloads) times: only SpeechTranscriber.download() can stop it safely")
    }

    // MARK: Which model

    // Asked for by the file of "Translate to English", the other model would be loaded, download
    // included, by the first dictation or key press during the download.
    for function in ["prepareSTT", "prewarmSTTIfNeeded", "startTranscription", "transcribeSTT", "reloadSTTForChoiceChange"] {
        let text = body(function, in: dictation)
        if !text.contains("speechModel") || text.contains("activeChoice") || text.contains("Paths.sttTranslate") {
            failures.append("\(function)() must ask for speechModel: during the translation model's download that is the normal one")
        }
    }
    let start = body("startTranscription", in: dictation)
    if !inOrder(["let translate = speechModel.canTranslate", "typedAsSpoken = translateToEnglish && !translate"], in: start) {
        failures.append("startTranscription() must take the task from the model that transcribes, and note a dictation that is typed as spoken")
    }
    // The setting is English in most copies: Greek "typed as spoken" with it comes out mangled.
    if !body("readLanguage", in: dictation).contains("if readTranslate() { return nil }") {
        failures.append("readLanguage() must detect the language as long as Translate to English is on, during the model's download too")
    }
    for function in ["handlePushToTalkResult", "handleHandsFreeResult"] where !body(function, in: dictation).contains("self.tellTypedAsSpoken(") {
        failures.append("\(function)() must say that a dictation was typed as spoken while translation is on (tellTypedAsSpoken)")
    }
    let reload = body("reloadSTTForChoiceChange", in: dictation)
    if !inOrder(["planTranslationDownload()", "let want = speechModel", "sttModelReady = false"], in: reload) {
        failures.append("reloadSTTForChoiceChange() must decide on the download before it resets the flags the decision reads")
    }
    // At launch too: quit during the download, or updated without its files, the app would else load
    // nothing that works until all of it is over.
    if !code("AppDelegate.swift").contains("dictationManager.reloadSTTForChoiceChange()") {
        failures.append("the app must load its speech model at launch with reloadSTTForChoiceChange(), which decides on the translation model's download")
    }
    // The normal model does not load either: then the other one is, or the app waits for ever.
    for function in ["prepareSTT", "prewarmSTTIfNeeded"] {
        let text = body(function, in: dictation)
        if !text.contains("self.modelIsReady(want)")
            || !inOrder(["guard !self.loadsTranslationModelInstead() else { return }", "self.sttFailed = true"], in: text) {
            failures.append("\(function)() must begin the translation model's download once the normal model is ready, and load that model at once when the normal one fails")
        }
    }
    if !body("modelIsReady", in: dictation).contains("if translationDownload == .running { fetchTranslationModel() }") {
        failures.append("modelIsReady() must fetch the translation model's files that waited for the normal model")
    }

    // MARK: What the windows say

    for name in ["Settings/GeneralTab.swift", "Settings/AdvancedTab.swift", "Diagnostics.swift"] {
        let text = code(name)
        if !text.contains("speechModel") {
            failures.append("\(name) must name dictation.speechModel: during the download the chosen model is not the one that works")
        }
    }
    for (name, text) in swiftFiles(in: Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer"))
    where text.contains("activeChoice.displayName") {
        failures.append("\(name) names the chosen speech model: DictationManager.speechModel is the one that transcribes")
    }
    let advanced = code("Settings/AdvancedTab.swift")
    if advanced.range(of: #"if dictationManager\.translationDownload == \.failed \{\s*Button\(action: \{ dictationManager\.retryTranslationDownload\(\) \}\)"#,
                      options: .regularExpression) == nil
        || !advanced.contains("? dictationManager.sttStatus ?? TranslationModelText.downloading(percent: nil)")
        || !advanced.contains(": TranslationModelText.downloadComesNext") {
        failures.append("Settings → Advanced must show how far the translation model's download is, why it broke off, and a Retry")
    }
    if !code("Settings/GeneralTab.swift").contains("dictationManager.translationDownload == .running") {
        failures.append("Settings → General must show the translation model's download with the models on their way")
    }
    if code("Settings/DictationTab.swift").range(of: #"Text\(dictationManager\.translationDownload == \.none\s*\? TranslationModelText\.translating : TranslationModelText\.notTranslatingYet\)"#,
                                                 options: .regularExpression) == nil {
        failures.append("Settings → Dictation must not say that it translates while dictation is typed as spoken")
    }
    let attention = code("Attention.swift")
    if !attention.contains("translationModelMissing: dictation.translationDownload == .failed")
        || !attention.contains("translation: dictation.translationDownload") {
        failures.append("the menu and its icon must follow the translation model's download")
    }
    return failures
}
