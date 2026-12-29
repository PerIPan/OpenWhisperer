import OpenWhispererKit

/// Checks for `ReplyQueue`: what is spoken next, how many may wait, and that stopping one text by
/// its id leaves the others alone.
func replyQueueFailures() -> [String] {
    var failures: [String] = []
    func check(_ ok: Bool, _ what: String) { if !ok { failures.append("ReplyQueue: \(what)") } }
    /// A queue where the first of `texts` is being spoken, and the texts' ids.
    func speaking(_ texts: String...) -> (queue: ReplyQueue, ids: [String]) {
        var queue = ReplyQueue()
        let ids = texts.compactMap { queue.add(text: $0, voice: "pocket:heart") }
        _ = queue.next()
        return (queue, ids)
    }

    // One after the other, in the order they came.
    var queue = ReplyQueue()
    check(queue.isIdle && !queue.isFull && queue.next() == nil, "starts idle")
    let one = queue.add(text: "one", voice: "pocket:heart"), two = queue.add(text: "two", voice: "pocket:de:jane")
    check(queue.current == nil && !queue.isIdle, "a text that only waits is not idle")
    let first = queue.next()
    check(first?.text == "one" && first?.voice == "pocket:heart" && first?.id == one && queue.current == first,
          "the first text is spoken first, with its voice and id")
    let second = queue.next()
    check(second?.text == "two" && second?.voice == "pocket:de:jane" && second?.id == two, "then the second")
    check(!queue.isIdle, "the last text is still being spoken")
    check(queue.next() == nil && queue.current == nil && queue.isIdle, "idle once the last one is over")

    // Who speaks stays with its own text; one without a name has none, whoever spoke before it.
    var named = ReplyQueue()
    _ = named.add(text: "one", voice: "", callerName: "atlas")
    _ = named.add(text: "two", voice: "")
    _ = named.add(text: "three", voice: "", callerName: "release")
    check((0..<3).map { _ in named.next()?.callerName } == ["atlas", nil, "release"], "each text carries its own speaker's name")

    // Printed, into a log or a file, a text shows its id and its length, and never itself or its name.
    var printed = ReplyQueue()
    let secret = printed.add(text: "the words", voice: "", callerName: "atlas") ?? ""
    check("\(printed)" == "now nothing, 1 waiting", "a queue is printed as what is spoken and how many wait (got \(printed))")
    let item = printed.next()
    _ = printed.add(text: "more words", voice: "")
    check(item.map { "\($0)" } == "text \(secret) (9 characters, with a name)", "a text is printed as its id, its length and that it has a name (got \(String(describing: item)))")
    check("\(printed)" == "now text \(secret) (9 characters, with a name), 1 waiting", "the one being spoken is printed the same way (got \(printed))")
    struct Holder { let queue: ReplyQueue }
    for text in ["\(printed)", String(reflecting: printed), "\(printed.waiting)", String(describing: item), String(reflecting: item),
                 "\(Holder(queue: printed))", "\(["next": item])"] where text.contains("words") || text.contains("atlas") {
        failures.append("ReplyQueue: a text or a name can be read in what is printed: \(text)")
    }

    // Ids: another program keeps them, so one must never name another text, not even after the app
    // was started again (a new queue).
    var other = ReplyQueue()
    let ids = (0..<20).compactMap { _ in queue.add(text: "same", voice: "") } + (0..<20).compactMap { _ in other.add(text: "same", voice: "") }
    check(Set(ids).count == 40 && ids.allSatisfy { !$0.isEmpty }, "every text has an id of its own, across queues too")

    // The cap counts what waits; the one being spoken comes on top.
    var full = speaking("spoken").queue
    for n in 0..<ReplyQueue.maxWaiting {
        check(!full.isFull, "not full with \(n) waiting")
        check(full.add(text: "\(n)", voice: "") != nil, "takes text \(n) of \(ReplyQueue.maxWaiting)")
    }
    check(ReplyQueue.maxWaiting == 32 && full.isFull, "full with 32 waiting")
    check(full.add(text: "one too many", voice: "") == nil && full.waiting.count == 32, "a text too many gets no id and does not wait")
    let freed = full.waiting[5].id
    check(full.remove(id: freed) == .waiting && !full.isFull && full.add(text: "now", voice: "") != nil, "a stopped text makes room")
    _ = full.next()
    check(!full.isFull && full.add(text: "again", voice: "") != nil && full.isFull, "so does one whose turn has come")

    // Stopping one text.
    var (stopped, abc) = speaking("a", "b", "c")
    check(stopped.remove(id: abc[1]) == .waiting && stopped.current?.text == "a" && stopped.waiting.map(\.text) == ["c"],
          "stopping a waiting text leaves the one being spoken and the rest")
    check(stopped.remove(id: abc[1]) == nil, "it can be stopped once")
    check(stopped.remove(id: abc[0]) == .current && stopped.current == nil && !stopped.isIdle && stopped.waiting.map(\.text) == ["c"],
          "stopping the text being spoken keeps the one that waits")
    check(stopped.next()?.id == abc[2], "which is spoken next")
    check(stopped.remove(id: abc[2]) == .current && stopped.isIdle, "stopping the only text leaves nothing")

    // Over, unknown, empty: nothing is touched.
    (stopped, abc) = speaking("a", "b", "c")
    _ = stopped.next()
    for id in [abc[0], "unknown", ""] {
        check(stopped.remove(id: id) == nil, "\(id.debugDescription) names no text that is here")
    }
    check(stopped.current?.text == "b" && stopped.waiting.map(\.text) == ["c"], "an id that names nothing stops nothing")

    // Barge-in.
    stopped.removeAll()
    check(stopped.isIdle && stopped.remove(id: abc[1]) == nil && stopped.remove(id: abc[2]) == nil, "after removeAll nothing is left to stop")

    // The trigger key went down. A shortcut (Ctrl+C) leaves every text; through 2.1.2 the press
    // itself had already thrown all of them away.
    var (held, texts) = speaking("a", "b", "c")
    check(!held.isPaused, "no press, no pause")
    held.pause()
    check(held.isPaused && held.current?.text == "a" && held.waiting.map(\.text) == ["b", "c"], "a press removes nothing")
    held.goOn()
    check(!held.isPaused && held.current?.text == "a" && held.waiting.map(\.text) == ["b", "c"], "nor does a shortcut")
    check(!held.dropPaused() && held.waiting.count == 2, "a dictation without a press before it drops nothing")

    // A dictation drops what was there when the key went down, and nothing that came later: that
    // text waits for the recording to end, as it always has.
    held.pause()
    let later = held.add(text: "later", voice: "")
    check(held.dropPaused() && held.current == nil && held.waiting.map(\.id) == [later].compactMap { $0 } && !held.isPaused,
          "a dictation drops the texts from before the press only")
    held.removeAll()
    held.pause()
    let first2 = held.add(text: "came during the press", voice: "")
    _ = held.next()
    check(!held.dropPaused() && held.current?.id == first2, "a text that came during the press stays, also when its turn has come")

    // One text is stopped by its id, or everything is, while the key is down.
    (held, texts) = speaking("a", "b", "c")
    held.pause()
    check(held.remove(id: texts[0]) == .current && held.isPaused, "a text can be stopped during the press")
    _ = held.next()
    check(held.dropPaused() && held.isIdle, "and the one whose turn came is dropped with the rest")
    (held, texts) = speaking("a", "b")
    held.pause()
    held.removeAll()
    check(held.isPaused, "the press goes on when everything is stopped")
    let after = held.add(text: "preview", voice: "")
    _ = held.next()
    check(!held.dropPaused() && held.current?.id == after && !held.isPaused, "and what is spoken after it stays")
    // A second press while the first is still open counts from the second.
    (held, texts) = speaking("a")
    held.pause()
    _ = held.add(text: "b", voice: "")
    held.pause()
    check(held.dropPaused() && held.isIdle, "a new press holds what is there then")

    let message = ReplyQueue.fullMessage
    check(message.hasPrefix("Not spoken: ") && message.contains("32") && message.hasSuffix(".")
          && message.filter { $0 == "." }.count == 1 && !message.contains("Do not retry"),
          "the full queue's answer is one sentence in the other answers' shape, and allows a later try (got \(message))")

    return failures
}
