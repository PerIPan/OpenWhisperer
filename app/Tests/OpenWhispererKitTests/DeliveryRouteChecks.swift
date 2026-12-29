import OpenWhispererKit

/// Checks for `DeliveryRoute`: a dictation goes to its target or nowhere, never to the app in
/// front. Each row fails when the guard it stands for is taken out.
func deliveryRouteFailures() -> [String] {
    var failures: [String] = []
    let terminal: Int32 = 10, focus: Int32 = 20, other: Int32 = 30, own: Int32 = 40, quit: Int32 = 99
    let isAlive: (Int32) -> Bool = { [terminal, focus, other, own].contains($0) }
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
        // Another app is in front, or macOS names none: that changes nothing.
        for front in [terminal, other, nil] {
            let got = DeliveryRoute.decide(focus: resolution, captured: captured, front: front, own: own, isAlive: isAlive, appName: name)
            if got != expected { failures.append("DeliveryRoute.decide, \(what), \(front.map(String.init) ?? "no app") in front: \(got); expected \(expected)") }
        }
        // A window of Open Whisperer is: a dictation without a target would go into it.
        let toOwn = DeliveryRoute.decide(focus: resolution, captured: captured, front: own, own: own, isAlive: isAlive, appName: name)
        let refused = expected == .deliver(to: 0) ? .refuse(.noAppToTypeInto) : expected
        if toOwn != refused { failures.append("DeliveryRoute.decide, \(what), Open Whisperer in front: \(toOwn); expected \(refused)") }
    }

    let keys: [(String, Int32, Int32?, Bool)] = [
        ("target in front", terminal, terminal, true),
        ("another app in front", terminal, other, false),
        ("no app in front", terminal, nil, false),
        ("target quitting, still reported in front", quit, quit, false),
        ("nothing captured", 0, other, true),
    ]
    for (what, target, front, expected) in keys {
        if DeliveryRoute.keysReach(target, front: front, inUse: false, isAlive: isAlive) != expected {
            failures.append("DeliveryRoute.keysReach, \(what): \(!expected)")
        }
        // A menu of Open Whisperer is open: it has the keys, whatever app is in front.
        if DeliveryRoute.keysReach(target, front: front, inUse: true, isAlive: isAlive) {
            failures.append("DeliveryRoute.keysReach, \(what), a menu of Open Whisperer open: true; letters and Return would go into that menu")
        }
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
        let got = DeliveryRoute.refusal(of: what, appName: "Mail", targetAlive: alive, inUse: false)
        if got != expected { failures.append("DeliveryRoute.refusal of \(what), target alive \(alive): \(got); expected \(expected)") }
        // The target may well be in front, and without one (0) it counts as not alive: neither is the reason.
        let inUse = DeliveryRoute.refusal(of: what, appName: "Mail", targetAlive: alive, inUse: true)
        if inUse != .openWhispererInUse(what) {
            failures.append("DeliveryRoute.refusal of \(what), target alive \(alive), a menu of Open Whisperer open: \(inUse)")
        }
    }
    return failures + typingFailures()
}

/// A text typed one key event after the other: where it stops, what is said about it, and that it
/// always ends, once. Half a text must never count as typed: Enter would follow.
private func typingFailures() -> [String] {
    var failures: [String] = []
    // The emoji lies across the first piece's end: a text cut by units would break it.
    let text = String(repeating: "a", count: TypedText.chunkLimit - 1) + "🙂" + String(repeating: "b", count: TypedText.chunkLimit - 2) + "c"
    let pieces = TypedText.chunks(text)
    guard pieces.count == 3 else { return ["typingFailures needs a text of three pieces, has \(pieces.count)"] }

    // The answers to the pieces in turn; the pieces that must be handed over; how it must end.
    let rows: [(String, [DeliveryRoute.KeyPost], Int, DeliveryRoute.Typing)] = [
        ("the whole text", [.posted, .posted, .posted], 3, .typed),
        ("the target never came to the front", [.notInFront, .posted, .posted], 1, .notInFront(after: 0)),
        ("the target left the front", [.posted, .notInFront, .posted], 2, .notInFront(after: 1)),
        ("no permission", [.notAllowed, .posted, .posted], 1, .notAllowed(after: 0)),
        ("the permission taken away", [.posted, .notAllowed, .posted], 2, .notAllowed(after: 1)),
        ("the permission taken away before the last piece", [.posted, .posted, .notAllowed], 3, .notAllowed(after: 2)),
        ("no key event", [.failed, .posted, .posted], 1, .failed(after: 0)),
        ("no key event for the last piece", [.posted, .posted, .failed], 3, .failed(after: 2)),
    ]
    for (what, answers, handed, expected) in rows {
        var posted: [[UInt16]] = []
        var waiting: [() -> Void] = []
        var ends: [DeliveryRoute.Typing] = []
        DeliveryRoute.type(text, post: { piece in
            defer { posted.append(piece) }
            return posted.count < answers.count ? answers[posted.count] : .failed
        }, wait: { waiting.append($0) }, completion: { ends.append($0) })
        var waits = 0
        while !waiting.isEmpty, waits < 10 {
            waits += 1
            waiting.removeFirst()()
        }
        if waits != answers.prefix(handed).filter({ $0 == .posted }).count {
            failures.append("DeliveryRoute.type, \(what): waited \(waits) times; it must wait after each piece that was typed")
        }
        if posted != Array(pieces.prefix(handed)) {
            failures.append("DeliveryRoute.type, \(what): \(posted.count) pieces handed over; expected the first \(handed) of TypedText.chunks, in order")
        }
        if ends != [expected] {
            failures.append("DeliveryRoute.type, \(what): ended with \(ends); expected \(expected), once (never: the dictation does not end)")
        }
    }

    // nil, and only nil, counts as typed.
    let refusals: [(DeliveryRoute.Typing, Bool, DeliveryRefusal?)] = [
        (.typed, true, nil),
        (.typed, false, nil),
        (.notInFront(after: 0), true, .notInFront(appName: "Mail")),
        (.notInFront(after: 0), false, .targetQuit),
        (.notInFront(after: 1), true, .partlyTyped(appName: "Mail")),
        (.notInFront(after: 1), false, .partlyTyped(appName: "Mail")),
        (.notAllowed(after: 0), true, .typingNotAllowed(inPart: false)),
        (.notAllowed(after: 1), true, .typingNotAllowed(inPart: true)),
        (.notAllowed(after: 20), false, .typingNotAllowed(inPart: true)),
        (.failed(after: 0), true, .typingFailed(inPart: false)),
        (.failed(after: 1), true, .typingFailed(inPart: true)),
        (.failed(after: 20), false, .typingFailed(inPart: true)),
    ]
    for (typing, alive, expected) in refusals {
        let got = DeliveryRoute.refusal(after: typing, appName: "Mail", targetAlive: alive, inUse: false)
        if got != expected {
            failures.append("DeliveryRoute.refusal after \(typing), target alive \(alive): \(String(describing: got)); expected \(String(describing: expected))")
        }
    }
    // With a menu of Open Whisperer open, only a text that stopped for the keys is told by it.
    let inUse: [(DeliveryRoute.Typing, DeliveryRefusal?)] = [
        (.typed, nil),
        (.notInFront(after: 0), .openWhispererInUse(.firstText)),
        (.notInFront(after: 1), .openWhispererInUse(.moreText)),
        (.notAllowed(after: 1), .typingNotAllowed(inPart: true)),
        (.failed(after: 0), .typingFailed(inPart: false)),
    ]
    for (typing, expected) in inUse {
        let got = DeliveryRoute.refusal(after: typing, appName: "Mail", targetAlive: true, inUse: true)
        if got != expected {
            failures.append("DeliveryRoute.refusal after \(typing), a menu of Open Whisperer open: \(String(describing: got)); expected \(String(describing: expected))")
        }
    }
    return failures
}
