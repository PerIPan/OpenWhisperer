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

    // A row can't be drawn without these.
    for integration in Integration.allCases {
        for text in [integration.name, integration.whatItIs, integration.withOpenWhisperer, integration.whenItCalls]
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

    // The words.
    check("the status words", Integration.statusText(isConnected: true) == "Connected"
          && Integration.statusText(isConnected: false) == "Not connected")
    check("a closed section names who is connected", Integration.summary(of: [.hcGUI]) == "hcGUI connected")
    check("a closed section says nothing of nobody", Integration.summary(of: []) == nil)
    check("the help names the window and the look", Integration.help.contains("\(Int(Integration.callWindow)) seconds")
          && Integration.help.contains(Integration.checkAgain))
    return failures
}
