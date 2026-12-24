import OpenWhispererKit

/// Checks for `DeliveryRoute`: a dictation goes to its target or nowhere, never to the app in
/// front. Each row fails when the guard it stands for is taken out.
func deliveryRouteFailures() -> [String] {
    var failures: [String] = []
    let terminal: Int32 = 10, focus: Int32 = 20, other: Int32 = 30, quit: Int32 = 99
    let isAlive: (Int32) -> Bool = { [terminal, focus, other].contains($0) }
    let missing = AutoFocusResolution.notRunning(.name("Ghostty"))
    let notOpen = DeliveryRoute.refuse(.focusAppNotOpen(appName: "«Ghostty»"))
    let name: (FocusTarget) -> String = { if case .name(let name) = $0 { return "«\(name)»" } else { return "?" } }

    let routes: [(String, AutoFocusResolution, Int32, DeliveryRoute)] = [
        ("the app dictated into", .off, terminal, .deliver(to: terminal)),
        ("the app dictated into has quit", .off, quit, .refuse(.targetQuit)),
        ("nothing captured", .off, 0, .deliver(to: 0)),
        ("App Focus wins over the captured app", .running(pid: focus), terminal, .deliver(to: focus)),
        ("App Focus, nothing captured", .running(pid: focus), 0, .deliver(to: focus)),
        ("App Focus, captured app has quit", .running(pid: focus), quit, .deliver(to: focus)),
        ("the App Focus app quit just now", .running(pid: quit), terminal, .refuse(.targetQuit)),
        ("App Focus app not open", missing, terminal, notOpen),
        ("App Focus app not open, nothing captured", missing, 0, notOpen),
    ]
    for (what, resolution, captured, expected) in routes {
        let got = DeliveryRoute.decide(focus: resolution, captured: captured, isAlive: isAlive, appName: name)
        if got != expected { failures.append("DeliveryRoute.decide, \(what): \(got); expected \(expected)") }
    }

    let keys: [(String, Int32, Int32?, Bool)] = [
        ("target in front", terminal, terminal, true),
        ("another app in front", terminal, other, false),
        ("no app in front", terminal, nil, false),
        ("target quitting, still reported in front", quit, quit, false),
        ("nothing captured", 0, other, true),
    ]
    for (what, target, front, expected) in keys
    where DeliveryRoute.keysReach(target, front: front, isAlive: isAlive) != expected {
        failures.append("DeliveryRoute.keysReach, \(what): \(!expected)")
    }

    let refusals: [(DeliveryRoute.Keys, Bool, DeliveryRefusal)] = [
        (.firstText, true, .notInFront(appName: "Mail")),
        (.firstText, false, .targetQuit),
        (.moreText, true, .partlyTyped(appName: "Mail")),
        (.moreText, false, .partlyTyped(appName: "Mail")),
        (.enter(afterText: true), true, .notSubmitted(appName: "Mail")),
        (.enter(afterText: false), true, .enterNotPressed(appName: "Mail")),
    ]
    for (what, alive, expected) in refusals {
        let got = DeliveryRoute.refusal(of: what, appName: "Mail", targetAlive: alive)
        if got != expected { failures.append("DeliveryRoute.refusal of \(what), target alive \(alive): \(got); expected \(expected)") }
    }
    return failures
}
