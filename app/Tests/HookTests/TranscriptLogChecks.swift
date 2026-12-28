import Foundation

/// Dictated and heard text never goes to the system log or to the debug log.
///
/// Through 2.1.1 every dictation was logged with `%{public}@`, so any administrator of the Mac
/// could read it, and a sysdiagnose carried it along. Hands-Free wrote all it heard to
/// `paste_debug.log`, which Copy Diagnostics quotes. Log the character count instead. The app
/// target is not unit-testable here, so its source is checked, comments stripped.
///
/// Nor does the name of who speaks (`callerName`), which another program sends beside a text. A
/// queue's `item` and a `request` hold both, the text and the name, and so do the queue itself
/// (`queue`, its copy `now`, `current`) and the bytes of a request (`buf`). `ReplyQueue` and its texts
/// are printed without either (`replyQueueFailures`, Kit), which covers a file too; this covers the rest.
func transcriptLogFailures() -> [String] {
    // What the check itself must catch and let through.
    let caught = [
        #"os_log(.default, log: dictLog, "Transcribed: %{public}@, inserting into PID %d", finalText, pid)"#,
        #"os_log(.default, log: dictLog, "HF transcribed: %{public}@", cleaned)"#,
        #"os_log(.default, log: dictLog, "Transcribed: %{private}@", transcript.text)"#,
        #"NSLog("heard \(text) (\(text.count) chars)")"#,
        "os_log(.default, log: dictLog,\n       \"Kept: %{public}@\",\n       lastTranscription)",
        #"logger.info("typed \(trimmed.prefix(20))")"#,
        #"kwLog("Heard: \"\(text)\"")"#,
        #"DebugLog.log("typing \(chunks[index])")"#,
        #"NSLog("from \(callerName ?? "nobody")")"#,
        #"NSLog("Speaking \(item)")"#,
        #"NSLog("next: %@", String(describing: item.voice))"#,
        #"DebugLog.log("play: \(request)")"#,
        #"NSLog("queue: \(now)")"#,
        #"NSLog("queue: \(queue)")"#,
        #"NSLog("queue: \(String(describing: queue.current))")"#,
        #"NSLog("waiting: \(queue.waiting.map(\.text))")"#,
        #"NSLog("play: \(input)")"#,
        #"NSLog("%@", String(decoding: buf, as: UTF8.self))"#,
        #"NSLog("clip \(clipped)")"#,
    ]
    let passed = [
        #"os_log(.default, log: dictLog, "Transcribed %d chars, inserting into PID %d", finalText.count, pid)"#,
        #"NSLog("not spoken (\(text.count) chars)")"#,
        #"NSLog("the text (text) is not logged")"#,
        #"insertText(text, intoPID: pid)"#,
        #"kwLog("Stopped, \(lastProcessedText.count) characters heard")"#,
        #"NSLog("Speaking \(item.text.count) chars")"#,
        #"NSLog("the item of a request is not logged")"#,
        #"NSLog("dropped (\(queue.waiting.count + 1) texts, \(now.waiting.isEmpty), \(input.count) chars)")"#,
    ]
    var failures: [String] = []
    for line in caught where transcriptLogCalls(in: line).isEmpty {
        failures.append("transcriptLogCalls missed: \(line)")
    }
    for line in passed where !transcriptLogCalls(in: line).isEmpty {
        failures.append("transcriptLogCalls wrongly caught: \(line)")
    }

    let sources = Hook.repoRoot.appendingPathComponent("app/Sources")
    var read = 0
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        read += 1
        for call in transcriptLogCalls(in: swiftCodeOnly(source)) {
            failures.append("\(url.lastPathComponent) logs dictated or spoken text, or who speaks; log the character count: \(call)")
        }
    }
    if read < 50 { failures.append("transcriptLogFailures read only \(read) files under \(sources.path)") }
    return failures
}

/// The log calls in `code` that are handed a text, not just its length.
func transcriptLogCalls(in code: String) -> [String] {
    logCalls(in: code, handed: #"\b(text|finalText|cleaned|trimmed|corrected|defillered|transcript|transcription|lastTranscription"#
        + #"|utterance|sentences?|phrase|prompt|heard|spoken|pieces|samples|chunks?|lastProcessedText"#
        + #"|callerName|item|request|queue|now|current|input|clipped|buf)\b"#
        + #"(?!\s*\.(text\.|waiting\.)?(utf16\.)?(count|isEmpty|missing)\b)"#)
}

/// The log calls in `code` with something in their arguments that matches `pattern`; the words of
/// string literals do not count, what is interpolated into them does.
func logCalls(in code: String, handed pattern: String) -> [String] {
    let logCall = #"\b(os_log|NSLog|kwLog|print|debugPrint|dump)\s*\(|\.(log|trace|debug|info|notice|warning|error|critical|fault)\("#
    var calls: [String] = []
    var from = code.startIndex
    while let call = code.range(of: logCall, options: .regularExpression, range: from..<code.endIndex) {
        var index = call.upperBound
        let arguments = swiftExpression(in: code, from: &index)
        if arguments.range(of: pattern, options: .regularExpression) != nil {
            calls.append(String(code[call.lowerBound..<index]))
        }
        from = call.upperBound
    }
    return calls
}

/// The code from `index` to the closing parenthesis of the call it is in: without the words of
/// string literals, but with what is interpolated into them. `index` ends after the parenthesis.
private func swiftExpression(in code: String, from index: inout String.Index) -> String {
    var expression = ""
    var depth = 1
    var inString = false
    while index < code.endIndex {
        let character = code[index]
        index = code.index(after: index)
        if inString {
            if character == "\"" {
                inString = false
            } else if character == "\\", index < code.endIndex {
                let escaped = code[index]
                index = code.index(after: index)
                if escaped == "(" { expression += " " + swiftExpression(in: code, from: &index) + " " }
            }
            continue
        }
        switch character {
        case "\"": inString = true
        case "(": depth += 1
        case ")":
            depth -= 1
            if depth == 0 { return expression }
        default: break
        }
        expression.append(character)
    }
    return expression
}
