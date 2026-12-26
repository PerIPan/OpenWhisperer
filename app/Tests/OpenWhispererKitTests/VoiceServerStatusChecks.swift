import Foundation
import OpenWhispererKit

/// The Server card in Settings → Advanced: when the port can be edited, and what the row says.
func voiceServerStatusFailures() -> [String] {
    var failures: [String] = []
    func check(_ label: String, _ ok: Bool) {
        if !ok { failures.append("VoiceServerStatus: \(label)") }
    }

    // A taken port ends in `.error`; if the field were locked there, nothing in the app could
    // choose another one.
    check("the port can be edited after a failed start", VoiceServerStatus.error.portIsEditable)
    check("the port can be edited while stopped", VoiceServerStatus.stopped.portIsEditable)
    check("the port is locked while running", !VoiceServerStatus.running.portIsEditable)
    check("the port is locked while starting", !VoiceServerStatus.starting.portIsEditable)

    // Another program on the port can answer the probe with 200, so "Reachable" needs the
    // server itself to be running.
    let inUse = VoiceServerStatus.startFailure(port: 8000, inUse: true, reason: "Address already in use")
    for status in [VoiceServerStatus.stopped, .starting, .error] {
        for reachable in [nil, true, false] as [Bool?] {
            let line = status.line(port: 8000, reachable: reachable, failure: inUse)
            check("\(status) never reads as reachable (probe \(String(describing: reachable)))",
                  !line.text.contains("eachable") && line.kind != .good)
        }
    }
    check("running and answered",
          VoiceServerStatus.running.line(port: 9000, reachable: true, failure: "") == .init("Reachable on port 9000", .good))
    check("running and not answered",
          VoiceServerStatus.running.line(port: 9000, reachable: false, failure: "") == .init("Not reachable on port 9000", .problem))
    check("running, not asked yet, is no problem",
          VoiceServerStatus.running.line(port: 9000, reachable: nil, failure: "").kind == .neutral)

    // The reason is shown in words, and a server stopped on purpose is not "not installed".
    check("a taken port is named", inUse == "Port 8000 is used by another program.")
    check("a failed start shows its reason",
          VoiceServerStatus.error.line(port: 8000, reachable: nil, failure: inUse) == .init(inUse, .problem))
    check("another failure keeps the system's words",
          VoiceServerStatus.startFailure(port: 8000, inUse: false, reason: "No route").contains("No route"))
    // A server that ran and then failed did start, so it must not say that it could not.
    let died = VoiceServerStatus.runFailure(port: 8000, reason: "Network is down")
    check("a server that failed while it ran says so (got \(died))",
          died == "The voice server stopped by itself on port 8000 (Network is down).")
    check("and the Server card shows it", VoiceServerStatus.error.line(port: 8000, reachable: true, failure: died) == .init(died, .problem))
    check("stopped", VoiceServerStatus.stopped.line(port: 8000, reachable: nil, failure: "") == .init("Stopped", .neutral))

    return failures
}
