import Foundation
import OpenWhispererKit

/// Checks for `Integration` (who called, read from the `User-Agent` header, and the words of
/// Settings → Agents → Integrations) and `IntegrationCalls` (when each of them last called).
func integrationFailures() -> [String] {
    var failures: [String] = []
    func check(_ what: String, _ ok: Bool) {
        if !ok { failures.append("Integration: \(what)") }
    }

    // "hcGUI" alone is what it sends; a version may follow one day.
    let known = ["hcGUI", "hcGUI/1.4.0", "hcgui/2", "HCGUI", " hcGUI ", "\thcGUI", "hcGUI/", "hcGUI /1",
                 "hcGUI/" + String(repeating: "1", count: 58)]
    for value in known where Integration.named(in: value) != .hcGUI {
        failures.append("Integration: \(value.debugDescription) is hcGUI")
    }
    let unknown = ["curl/8.7.1", "Python-urllib/3.13", "", " ", "/", "/hcGUI", String(repeating: "h", count: 200),
                   "hcGUI/" + String(repeating: "1", count: 59), "hcGUI evil/1", "evil hcGUI/1", "hcGUI/1.4.0 curl/8.7.1",
                   "hcGUI/1.4.0 (macOS)", "hcGUI\n", "hcGUI/1\r", "hc\u{0}GUI", "hcGUI/1\u{0}", "hcGUI2", "hc", "hcGUİ"]
    for value in unknown where Integration.named(in: value) != nil {
        failures.append("Integration: \(value.debugDescription) names nobody known")
    }
    check("a caller that sends no name is nobody", Integration.named(in: nil) == nil)

    // Connected: the call came in the 10 seconds before the look.
    let look: TimeInterval = 1000
    check("the window is 10 seconds", Integration.callWindow == 10)
    for (lastCall, connected) in [(1000, true), (999, true), (990, true), (989.9, false), (0, false), (1000.1, false)] as [(TimeInterval, Bool)]
    where Integration.isConnected(lastCall: lastCall, lookedAt: look) != connected {
        failures.append("Integration: a call at \(lastCall), looked at \(look), should be \(connected ? "connected" : "not connected")")
    }
    check("never called is not connected", !Integration.isConnected(lastCall: nil, lookedAt: look))

    // The board: only a known name is kept, the newest call counts, and a look changes nothing.
    let calls = IntegrationCalls()
    check("nobody is connected before a call", calls.connected(at: 1) == [])
    calls.note(userAgent: nil, at: 100)
    calls.note(userAgent: "curl/8.7.1", at: 100)
    check("a call without a known name counts for nobody", calls.connected(at: 100) == [])
    calls.note(userAgent: "hcGUI", at: 100)
    check("a named call connects", calls.connected(at: 110) == [.hcGUI] && calls.connected(at: 110) == [.hcGUI])
    check("a look after the window finds nobody", calls.connected(at: 111) == [])
    calls.note(userAgent: "hcGUI", at: 120)
    check("the newest call counts", calls.connected(at: 121) == [.hcGUI])
    // Both ends read the same clock when none is passed.
    calls.note(userAgent: "hcGUI")
    check("a call is seen by a look right after it", calls.connected() == [.hcGUI])
    // The clock is not even read for a caller nobody knows.
    var clockReads = 0
    func clock() -> TimeInterval { clockReads += 1; return 1 }
    calls.note(userAgent: nil, at: clock())
    calls.note(userAgent: "curl/8.7.1", at: clock())
    check("an unknown caller costs no reading of the clock", clockReads == 0)

    // An open stream counts as a call, for as long as it is open. A reader that connects again opens the
    // new one before the old one has ended, or after.
    let streams = IntegrationCalls()
    check("note says who called", streams.note(userAgent: "hcGUI/1.5.0", at: 100) == .hcGUI
          && streams.note(userAgent: "curl/8.7.1", at: 100) == nil && streams.note(userAgent: nil, at: 100) == nil)
    streams.streamOpened(by: nil)
    check("a stream of nobody known counts for nobody", streams.connected(at: 200) == [])
    streams.streamOpened(by: .hcGUI)
    check("an open stream counts, however long ago the call was", streams.connected(at: 5000) == [.hcGUI])
    streams.streamOpened(by: .hcGUI)
    streams.streamEnded(by: .hcGUI)
    check("one of two streams has ended", streams.connected(at: 5000) == [.hcGUI])
    streams.streamEnded(by: nil)
    check("the end of a stream of nobody known counts for nobody", streams.connected(at: 5000) == [.hcGUI])
    streams.streamEnded(by: .hcGUI)
    check("the last stream has ended", streams.connected(at: 5000) == [])
    streams.streamOpened(by: .hcGUI)
    check("a stream after that counts again", streams.connected(at: 5000) == [.hcGUI])
    streams.streamEnded(by: .hcGUI)
    check("a call just before is still one when its stream has ended", streams.connected(at: 110) == [.hcGUI])

    // A row can't be drawn without these.
    for integration in Integration.allCases {
        for text in [integration.name, integration.whatItIs, integration.withOpenWhisperer, integration.limit, integration.whenItCalls]
        where text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.contains("\n") {
            failures.append("Integration.\(integration): a name or a line is empty or not one line: \(text.debugDescription)")
        }
        check("\(integration)'s page is https on github.com", integration.page.scheme == "https" && integration.page.host == "github.com"
              && integration.page.path.split(separator: "/").count == 2)
        check("\(integration) is found by the name it sends", Integration.named(in: integration.product) == integration)
        check("the help says when \(integration.name) calls", Integration.help.contains(integration.whenItCalls))
    }
    check("the names sent differ", Set(Integration.allCases.map { $0.product.lowercased() }).count == Integration.allCases.count)
    check("hcGUI's page", Integration.hcGUI.page.absoluteString == "https://github.com/PerIPan/herdr-core-GUI")

    // What is said of hcGUI is what its source does (read 26 Dec 2026, and 1.4.1 on 1 Jan 2027). Its voice
    // speaks one line, not the answer, for Claude Code and, from 1.4.1 and with its extension in Pi, for Pi.
    // With its voice off it still calls when a person has it read an answer aloud or opens its list of
    // voices, so it does not call "only" while its voice is on.
    let does = Integration.hcGUI.withOpenWhisperer
    check("hcGUI's line says that one line is spoken", does.contains("one line of ") && !does.contains("read aloud"))
    check("hcGUI's line names the two agents it speaks for, and no other", does.contains("Claude Code's or Pi's answer to a dictated prompt")
          && !does.contains("Codex") && !does.contains("Antigravity"))
    check("hcGUI's line says what Pi's answers need", does.contains("Pi's answers need hcGUI 1.4.1 or newer and its extension in Pi."))
    let limit = Integration.hcGUI.limit
    check("hcGUI's limit names the agents it does not speak for, and no other, whose voice is heard, and the way out",
          limit.contains("A Claude Code or a Pi on this Mac that is connected above") && limit.contains("not by hcGUI")
          && limit.contains("in the voice of Settings → Voice") && limit.contains("Disconnect leaves it to hcGUI")
          && limit.contains("its own two hooks on this Mac, or for a Pi its own extension")
          && !limit.contains("Codex") && !limit.contains("Antigravity") && !limit.contains("an agent"))
    // Three cases in which hcGUI can read a connected one, with its hooks or its extension there. Its key p
    // reads the last answer to any prompt. Our extension hears nothing of a prompt sent while Pi works. And
    // the hook, or our extension, claims a prompt only when it is exactly the dictated words.
    check("hcGUI's limit names its three cases: on request, a prompt sent while Pi worked, and one that was changed",
          limit.hasSuffix("Those also let hcGUI read a connected one aloud: on request, when a dictated prompt was sent while Pi worked (Open Whisperer does not see such a prompt), and when a dictated prompt was not sent exactly as dictated."))
    // "Let", and no promise: without its own extension in Pi hcGUI does not read such a prompt's answer, and
    // a model can still call `speak` by an earlier request.
    for word in ["never", "always", "only hcgui", "nobody"] where limit.lowercased().contains(word) {
        failures.append("Integration: hcGUI's limit promises more than was seen: \"\(word)\"")
    }
    let when = Integration.hcGUI.whenItCalls
    check("hcGUI calls while its voice is on, and not only then",
          when.contains("once a second while its voice is on") && !when.contains("only"))
    check("the app says which hcGUI has no voice, so a light that stays off has its reason",
          when.contains("releases up to 1.3.0 have no voice") && Integration.help.contains(when))

    // The words.
    check("the status words", Integration.statusText(isConnected: true) == "Connected"
          && Integration.statusText(isConnected: false) == "Not connected")
    check("a closed section names who is connected", Integration.summary(of: [.hcGUI]) == "hcGUI connected")
    check("a closed section says nothing of nobody", Integration.summary(of: []) == nil)
    check("the help says that an open stream counts", Integration.help.contains("An open stream, a connection on which it is told each change, counts as a call."))
    check("the help names the window and the look", Integration.help.contains("\(Int(Integration.callWindow)) seconds")
          && Integration.help.contains(Integration.checkAgain))
    return failures
}
