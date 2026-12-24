import Foundation
import OpenWhispererKit

/// Checks for `DiagLogTrim` — the size cap on the append-only `paste_debug.log`.
func diagLogTrimFailures() -> [String] {
    var failures: [String] = []
    func expect(_ condition: Bool, _ name: String, _ detail: String) {
        if !condition { failures.append("DiagLogTrim.\(name): \(detail)") }
    }
    func str(_ d: Data?) -> String? { d.map { String(decoding: $0, as: UTF8.self) } }

    // Under the cap (and exactly at it) is a no-op — the caller must not rewrite the file.
    expect(DiagLogTrim.trimmed(Data(), maxBytes: 100) == nil, "empty", "empty file trimmed")
    expect(DiagLogTrim.trimmed(Data(repeating: 0x61, count: 100), maxBytes: 100) == nil,
           "exactlyAtCap", "trimmed at exactly the cap")
    expect(DiagLogTrim.trimmed(Data(repeating: 0x61, count: 99), maxBytes: 100) == nil,
           "underCap", "trimmed under the cap")

    // Normal case: keeps whole trailing lines, dropping the partial one at the front.
    let lines = (1...40).map { "line\($0)" }.joined(separator: "\n") + "\n"
    let out = str(DiagLogTrim.trimmed(Data(lines.utf8), maxBytes: 100))
    expect(out != nil, "rotates", "nil for an over-cap log")
    if let out {
        expect(out.hasSuffix("line40\n"), "keepsNewest", "lost the newest line: \(out.suffix(20))")
        expect(!out.hasPrefix("\n"), "noLeadingNewline", "starts on a newline")
        expect(out.hasPrefix("line"), "wholeFirstLine", "first kept entry is a fragment: \(out.prefix(20))")
        expect(out.utf8.count <= 50, "halvesToBudget", "kept \(out.utf8.count) bytes, budget 50")
        expect(!out.contains("line1\n"), "dropsOldest", "kept the oldest line")
    }

    // The edge that used to truncate the file to zero bytes: the tail's only newline is its
    // last byte, so resuming after it would leave nothing. Keep the tail whole instead.
    let oneLine = Data((String(repeating: "x", count: 300) + "\n").utf8)
    let kept = DiagLogTrim.trimmed(oneLine, maxBytes: 100)
    expect(kept != nil, "singleLineRotates", "nil for an over-cap single line")
    expect((kept?.count ?? 0) > 0, "neverEmpties", "truncated the log to 0 bytes")

    // No newline anywhere in the tail — same rule, never empty.
    let noNewline = Data(String(repeating: "y", count: 300).utf8)
    expect((DiagLogTrim.trimmed(noNewline, maxBytes: 100)?.count ?? 0) > 0,
           "noNewlineNeverEmpties", "truncated a newline-free log to 0 bytes")

    // Degenerate budget must not trap.
    expect(DiagLogTrim.trimmed(Data(repeating: 0x61, count: 10), maxBytes: 0) == nil,
           "zeroBudget", "acted on a zero budget")

    // What hands-free heard never reaches the report; every other line does.
    let log = "[t] CGEvent typing done\n[t] [Keyword] Heard: \"our secret plan\"\n[t] [Keyword] Stopped\n"
    expect(DiagLogTrim.withoutHeardText(log) == "[t] CGEvent typing done\n[t] [Keyword] Stopped\n",
           "withoutHeardText", DiagLogTrim.withoutHeardText(log).debugDescription)

    return failures + cappedLogFailures()
}

/// Checks for `CappedLog`, on a real file: the cap holds for every line written, and what
/// Hands-Free heard is deleted from the file itself, once.
private func cappedLogFailures() -> [String] {
    var failures: [String] = []
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("owlog-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let log = CappedLog(url: folder.appendingPathComponent("paste_debug.log"), maxBytes: 2_000)
    func text() -> String { (try? String(contentsOf: log.url, encoding: .utf8)) ?? "" }

    log.removeHeardText()
    if FileManager.default.fileExists(atPath: log.url.path) {
        failures.append("CappedLog: removing heard text made a file where there was none")
    }
    for number in 1...500 { log.append("line \(number)") }
    let lines = text().split(separator: "\n")
    if text().utf8.count > 2_000 + 10 { failures.append("CappedLog: \(text().utf8.count) bytes, over the cap of 2,000") }
    if lines.last != "line 500" { failures.append("CappedLog: the newest line is missing, the last is \(lines.last ?? "")") }
    if lines.contains(where: { !$0.hasPrefix("line ") }) { failures.append("CappedLog: the cap cut a line in two") }

    try? "[t] [Keyword] Stopped\n[t] [Keyword] Heard: \"our secret plan\"\n".write(to: log.url, atomically: true, encoding: .utf8)
    log.removeHeardText()
    log.append("after")
    if text() != "[t] [Keyword] Stopped\nafter\n" { failures.append("CappedLog.removeHeardText left \(text().debugDescription)") }
    return failures
}
