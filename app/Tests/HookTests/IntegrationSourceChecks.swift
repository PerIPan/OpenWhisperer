import Foundation
import OpenWhispererKit

/// What a caller says about itself, and how Settings → Agents → Integrations shows it.
///
/// - A caller is noted only after the server has decided that it may call: a web page's request,
///   refused for its Origin header, could otherwise turn the light green.
/// - The `User-Agent` is used for that and nothing else. It is never logged.
/// - The light is read when the tab opens and when Check again is pressed, never watched (owner,
///   26 Dec 2026: "keep the process light").
/// - The README says of hcGUI what the app says of it.
///
/// The app target is not unit-testable here, so its source is checked, comments stripped.
func integrationSourceFailures() -> [String] {
    // What the log check itself must catch and let through.
    var failures: [String] = []
    for line in [#"NSLog("called by \(req.userAgent ?? "nobody")")"#, #"DebugLog.log("caller: \(userAgent)")"#,
                 #"os_log(.default, log: serverLog, "%{public}@", headerValue("user-agent:"))"#]
    where callerLogCalls(in: line).isEmpty {
        failures.append("callerLogCalls missed: \(line)")
    }
    for line in [#"NSLog("TTSHTTPServer: listener failed on port \(boundPort): \(err)")"#, #"note(userAgent: req.userAgent)"#]
    where !callerLogCalls(in: line).isEmpty {
        failures.append("callerLogCalls wrongly caught: \(line)")
    }

    let sources = Hook.repoRoot.appendingPathComponent("app/Sources")
    var code: [String: String] = [:]
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        code[url.lastPathComponent] = swiftCodeOnly(source)
    }
    func count(_ text: String, in code: String) -> Int { code.components(separatedBy: text).count - 1 }

    // The server.
    let server = code["TTSHTTPServer.swift"] ?? ""
    let note = "integrationCalls.note(userAgent: req.userAgent)"
    if let route = functionBody(named: "route", in: server),
       let trusted = route.range(of: "guard LoopbackCaller.isTrusted("),
       let noted = route.range(of: note),
       let answered = route.range(of: "switch (req.method") {
        let refusal = trusted.upperBound < noted.lowerBound ? route[trusted.upperBound..<noted.lowerBound] : ""
        if refusal.range(of: #"403 Forbidden[\s\S]*\breturn\s*\}"#, options: .regularExpression) == nil {
            failures.append("TTSHTTPServer.route() must note a caller only after LoopbackCaller.isTrusted has let it pass")
        }
        if noted.lowerBound > answered.lowerBound {
            failures.append("TTSHTTPServer.route() must note a caller before it answers, whatever is asked")
        }
    } else {
        failures.append("TTSHTTPServer.route() must check the caller, then have \(note), then answer")
    }

    // A program that reads the stream calls once and then only listens: its open stream counts. Each one
    // that is counted ends where its connection is taken out, or the light stays on for good.
    if !(functionBody(named: "route", in: server) ?? "").contains("let caller = Self.\(note)")
        || !(functionBody(named: "openStream", in: server) ?? "").contains("Self.integrationCalls.streamOpened(by: caller)")
        || functionBody(named: "endStream", in: server)?.range(
            of: #"guard let \(conn, caller\) = streams\.removeValue\(forKey: id\) else \{ return \}[\s\S]*Self\.integrationCalls\.streamEnded\(by: caller\)"#,
            options: .regularExpression) == nil {
        failures.append("TTSHTTPServer must count a stream for the caller that note() named, and end it once, with its connection")
    }
    for call in ["streamOpened(by: ", "streamEnded(by: "] {
        let calls = code.values.reduce(0) { $0 + count("integrationCalls.\(call)", in: $1) }
        if calls != 1 { failures.append("integrationCalls.\(call)…) must be called in one place, found \(calls)") }
    }

    // The header goes to that one place: not to a log, not to a file.
    let uses = code.values.reduce(0) { $0 + count(".userAgent", in: $1) }
    if uses != 1 { failures.append("a request's userAgent is read \(uses) times in app/Sources; only \(note) may") }
    for (name, text) in code {
        for call in callerLogCalls(in: text) { failures.append("\(name) logs what a caller said about itself: \(call)") }
    }

    // The section.
    let card = code["IntegrationsCard.swift"] ?? ""
    if card.isEmpty { failures.append("IntegrationsCard.swift could not be read") }
    let watching = #"\b(Timer|TimelineView|[pP]ublisher|Published|onReceive|ObservedObject|StateObject|EnvironmentObject|Observable"#
        + #"|Combine|asyncAfter|DispatchSource\w*|Task|task|sleep|onChange)\b"#
    if let found = card.range(of: watching, options: .regularExpression) {
        failures.append("IntegrationsCard has \(card[found]): the light is read once when the tab opens and once per press of Check again, never watched")
    }
    // One reader, called from two places: the tab opening, and the button.
    let looks = code.values.reduce(0) { $0 + count("integrationCalls.connected(", in: $1) }
    if looks != 1 || !(functionBody(named: "look", in: card) ?? "").contains("integrationCalls.connected(") {
        failures.append("only IntegrationsCard.look() may read who called, found \(looks) readings in app/Sources")
    }
    if count("look()", in: card) != 3 || count(".onAppear", in: card) != 1 {
        failures.append("IntegrationsCard must look twice in its code and no more: in its one onAppear, and in Check again")
    }

    // The same facts in the same words in the README, limits included.
    let readme = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("README.md"), encoding: .utf8)) ?? ""
    // Only "this Mac" is not the README's: it can be read on another one.
    let limit = Integration.hcGUI.limit.replacingOccurrences(of: "on this Mac", with: "on the same Mac")
    // Only where the README describes the section: a release note may say one of them too, and never changes.
    guard let start = readme.range(of: "The tab ends with **Integrations**"),
          let end = readme.range(of: "**Advanced**", range: start.upperBound..<readme.endIndex) else {
        return failures + ["README.md must describe Integrations, from \"The tab ends with **Integrations**\" to \"**Advanced**\""]
    }
    for sentence in [Integration.hcGUI.withOpenWhisperer, limit, Integration.hcGUI.whenItCalls]
    where !readme[start.lowerBound..<end.lowerBound].contains(sentence) {
        failures.append("README.md must say of hcGUI word for word what the app says, where it describes Integrations: \"\(sentence)\"")
    }

    // The README's own two sentences there. With Auto-Submit or in Hands-Free hcGUI reads only a prompt sent
    // exactly as dictated. And Disconnect removes a file: a Pi that runs has loaded it already.
    for sentence in ["After a changed prompt both can speak, unless **Speak** is set to Only when I dictate, Auto-Submit is on, or the mode is Hands-Free.",
                     "After **Disconnect** a Pi that already runs keeps Open Whisperer's extension until `/reload` or its next start."]
    where !readme[start.lowerBound..<end.lowerBound].contains(sentence) {
        failures.append("README.md must say where it describes Integrations: \"\(sentence)\"")
    }

    // What both say of a prompt sent while Pi works is true as long as our extension hears one event of Pi's.
    let pi = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("pi/openwhisperer.ts"), encoding: .utf8)) ?? ""
    let events = captures(#"\bpi\.on\(\s*["'](\w+)["']"#, in: pi).map { $0[0] }
    if events != ["before_agent_start"] {
        failures.append("pi/openwhisperer.ts hears \(events), not before_agent_start alone: see whether a prompt sent while Pi works is still missed, "
                        + "and change Integration.limit, README.md (Integrations, Troubleshooting) and AGENTS.md with it")
    }
    // Whoever hears nothing looks there, and may have no hcGUI.
    let silent = readme.range(of: "**No audio after response:**").map { readme[$0.upperBound...] } ?? ""
    if !silent.prefix(upTo: silent.range(of: "\n\n")?.lowerBound ?? silent.endIndex).contains("Open Whisperer does not see a prompt that is sent while Pi works") {
        failures.append("README.md must say under \"No audio after response\" that a prompt sent while Pi works is not seen")
    }
    return failures
}

/// The log calls in `code` that are handed a caller's `User-Agent`, or a whole request.
private func callerLogCalls(in code: String) -> [String] {
    logCalls(in: code, handed: #"\b(userAgent|req|headerValue)\b"#)
}
