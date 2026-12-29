import Foundation
import OpenWhispererKit

/// The app as the checks change it, and how often its state was read.
private final class App {
    var recording = false, speaking = false, muted = false
    var autoSubmit = false, handsFree = false
    var focus: String?, target: String?
    var dictation: StateReport.Dictation?
    private(set) var reads = 0

    var report: StateReport {
        StateReport(version: "2.2.1", recording: recording, speaking: speaking, muted: muted, autoSubmit: autoSubmit,
                    handsFree: handsFree, storedFocus: focus, dictation: dictation, target: target)
    }
    /// What `GET /v1/state` would answer now, as a line.
    var line: Data { report.json + Data([0x0A]) }

    func read() -> StateReport {
        reads += 1
        return report
    }
}

private extension StateReaders {
    /// A reader that was taken; nil when it was refused.
    mutating func joined(_ app: App) -> (id: Int, line: Data)? { try? join(state: app.read).get() }

    /// A reader whose first line is gone, so that it is free for the next one.
    mutating func rested(_ app: App) -> Int {
        guard let id = joined(app)?.id else { return -1 }
        _ = sent(id, state: app.read)
        return id
    }

    mutating func refusal(_ app: App) -> Refusal? {
        if case .failure(let refusal) = join(state: app.read) { return refusal }
        return nil
    }
}

/// Checks for `StateReaders`: who reads the stream of `GET /v1/events`, and what is sent to whom.
func stateReadersFailures() -> [String] {
    var failures: [String] = []
    func check(_ ok: Bool, _ what: String) { if !ok { failures.append("StateReaders: \(what)") } }
    func text(_ line: Data?) -> String { line.map { String(decoding: $0, as: UTF8.self) } ?? "nothing" }

    // MARK: A reader that joins

    var app = App(), readers = StateReaders()
    app.speaking = true
    app.target = "My\nTool\r"
    let first = readers.joined(app)
    check(first?.line == app.line, "a reader that joins gets the state at once (got \(text(first?.line)))")
    check(first?.line.filter { $0 == 0x0A }.count == 1 && first?.line.last == 0x0A && first?.line.contains(0x0D) == false,
          "a line has one line break, at its end, whatever is in a name")

    // MARK: What sends a line

    // Every key, changed alone. The settings are right in the next line, whoever it is sent for.
    let writtenAt = Date(timeIntervalSince1970: 1_798_294_221.5)
    let changes: [(key: String, sends: Bool, change: (App) -> Void)] = [
        ("recording", true, { $0.recording.toggle() }),
        ("speaking", true, { $0.speaking.toggle() }),
        ("muted", true, { $0.muted.toggle() }),
        ("target", true, { $0.target = "bundleid:com.mitchellh.ghostty" }),
        ("target", true, { $0.target = nil }),
        ("dictation", true, { $0.dictation = nil }),
        ("dictation", true, { $0.dictation = .init(writtenAt: writtenAt + 1, enter: true) }),
        ("dictation", true, { $0.dictation = .init(writtenAt: writtenAt, enter: false) }),
        ("dictation", true, { $0.dictation?.typed = true }),
        ("dictation", true, { $0.dictation?.typed = false }),
        ("submits", false, { $0.autoSubmit = true }),
        ("submits", false, { $0.handsFree = true }),
        ("focus", false, { $0.focus = "Code" }),
        ("focus", false, { $0.focus = nil }),
    ]
    for (n, (key, sends, change)) in changes.enumerated() {
        let name = "\(key) alone (change \(n))"
        app = App()
        app.target = "My Tool"
        app.focus = "bundleid:com.apple.Terminal"
        app.dictation = .init(writtenAt: writtenAt, enter: true)
        readers = StateReaders()
        let id = readers.rested(app)
        check(readers.changed(state: app.read).isEmpty, "a signal without a change sends nothing")
        let before = app.report.json
        change(app)
        check(app.report.json != before, "\(name): the check must change the state")
        let lines = readers.changed(state: app.read)
        check(lines == (sends ? [id: app.line] : [:]), "\(name) sends \(sends ? "the new state" : "nothing") (got \(lines.mapValues { text($0) }))")
        if sends { continue }
        app.recording = true
        check(readers.changed(state: app.read) == [id: app.line], "\(name) is right in the next line")
    }
    // A new key needs a line above. These two never change while the app runs.
    let keys = ((try? JSONSerialization.jsonObject(with: App().report.json)) as? [String: Any])?.keys.sorted() ?? []
    check(Set(keys) == Set(changes.map(\.key) + ["app", "version"]), "whether a change of it sends a line is to be said here for each of \(keys)")

    // MARK: One line under way

    app = App()
    readers = StateReaders()
    let slow = readers.joined(app)?.id ?? -1
    app.recording = true
    check(readers.changed(state: app.read).isEmpty, "nothing is sent while the first line is under way")
    app.recording = false
    app.speaking = true
    check(readers.changed(state: app.read).isEmpty, "nor for the change after it")
    // A setting without a signal of its own, changed after the last signal.
    app.autoSubmit = true
    var next = readers.sent(slow, state: app.read)
    check(next == app.line, "changes during a send go out as one line, with the state of that moment (got \(text(next)))")
    app.muted = true
    check(readers.changed(state: app.read).isEmpty, "that line is under way too")
    next = readers.sent(slow, state: app.read)
    check(next == app.line, "and what changed during it follows (got \(text(next)))")
    check(readers.sent(slow, state: app.read) == nil, "then there is nothing left to send")
    app.speaking = false
    check(readers.changed(state: app.read) == [slow: app.line], "and the reader is free again")

    app.recording = true
    _ = readers.changed(state: app.read)
    app.recording = false
    _ = readers.changed(state: app.read)
    check(readers.sent(slow, state: app.read) == nil, "what went there and back during a send sends nothing")
    app.recording = true
    check(readers.changed(state: app.read) == [slow: app.line], "and the reader is not left waiting by it")
    app.focus = "Code"
    _ = readers.changed(state: app.read)
    check(readers.sent(slow, state: app.read) == nil, "a setting changed during a send sends nothing by itself")

    // No signal, no look: a file changed by hand is not told by the end of a send.
    app.speaking = true
    _ = readers.changed(state: app.read)
    app.muted.toggle()
    check(readers.sent(slow, state: app.read) == nil, "the end of a send is no signal")

    // MARK: Several readers

    // Each is compared with what it was sent itself.
    app = App()
    readers = StateReaders()
    let fast = readers.rested(app)
    let stuck = readers.joined(app)?.id ?? -1
    app.recording = true
    check(readers.changed(state: app.read) == [fast: app.line], "a reader that is stuck holds nobody else up")
    _ = readers.sent(fast, state: app.read)
    app.recording = false
    app.speaking = true
    check(readers.changed(state: app.read) == [fast: app.line], "nor the line after it")
    let late = readers.rested(app)
    check(readers.sent(stuck, state: app.read) == app.line, "and gets one line for all it missed")
    _ = readers.sent(stuck, state: app.read)
    _ = readers.sent(fast, state: app.read)
    check(readers.changed(state: app.read).isEmpty, "all three know this state")
    app.speaking = false
    check(readers.changed(state: app.read) == [fast: app.line, stuck: app.line, late: app.line], "a change is sent to every reader")

    // MARK: How often the state is read

    // The state is four files and four locks: nobody asks for it, nobody reads it.
    app = App()
    readers = StateReaders()
    _ = readers.changed(state: app.read)
    check(app.reads == 0, "no reader: a signal does not read the state")
    let a = readers.joined(app)?.id ?? -1, b = readers.joined(app)?.id ?? -1
    check(app.reads == 2, "a reader that joins reads it once")
    app.recording = true
    _ = readers.changed(state: app.read)
    check(app.reads == 2, "a line under way to every reader: a signal does not read the state")
    _ = (readers.sent(a, state: app.read), readers.sent(b, state: app.read))
    check(app.reads == 4, "a reader that missed a signal reads it once")
    _ = (readers.sent(a, state: app.read), readers.sent(b, state: app.read))
    check(app.reads == 4, "a reader that missed none does not")
    app.recording = false
    check(readers.changed(state: app.read).count == 2 && app.reads == 5, "a signal reads it once for all readers")

    // MARK: How many may read

    app = App()
    readers = StateReaders()
    var ids: [Int] = []
    for n in 1...16 {
        guard let id = readers.joined(app)?.id else { check(false, "takes reader \(n)"); continue }
        ids.append(id)
        _ = readers.sent(id, state: app.read)
    }
    let reads = app.reads
    check(StateReaders.limit == 16 && readers.refusal(app) == .full && app.reads == reads, "the 17th is refused, and the state is not read for it")
    app.recording = true
    check(Set(readers.changed(state: app.read).keys) == Set(ids) && ids.count == 16, "the 16 go on reading")

    // One leaves while its line is under way; the end of that send comes after another took its place.
    readers.leave(ids[4])
    app.recording = false
    check(readers.changed(state: app.read).isEmpty && readers.sent(ids[4], state: app.read) == nil, "a reader that has left is sent nothing")
    guard let newcomer = readers.joined(app) else { return failures + ["StateReaders: a reader that leaves frees its place"] }
    check(newcomer.line == app.line && !ids.contains(newcomer.id), "the one that takes the place gets the state, and a number of its own")
    app.speaking = true
    _ = readers.changed(state: app.read)
    check(readers.sent(ids[4], state: app.read) == nil && readers.changed(state: app.read)[newcomer.id] == nil,
          "a send that ends after its reader has left does not count for another")
    check(readers.refusal(app) == .full, "it frees one place")
    readers.leave(ids[4])
    check(readers.refusal(app) == .full, "and only once, however often it is told")
    check(readers.sent(ids[5], state: app.read) == app.line, "the others stay as they were")

    // MARK: The server stops

    readers.leave(ids[0])
    let closed = readers.stop()
    check(closed.count == 15 && Set(closed) == Set(ids + [newcomer.id]).subtracting([ids[0], ids[4]]), "stop closes every reader that is there")
    let readsAtStop = app.reads
    app.muted = true
    check(readers.changed(state: app.read).isEmpty && readers.sent(ids[1], state: app.read) == nil, "then nothing is sent")
    check(readers.refusal(app) == .stopped, "a reader that comes late is refused, though there is room")
    readers.leave(ids[1])
    check(readers.refusal(app) == .stopped && readers.stop().isEmpty && app.reads == readsAtStop, "for good, and without a look at the state")
    var unused = StateReaders()
    check(unused.stop().isEmpty && unused.refusal(app) == .stopped, "also when nobody had read")

    // Written into the answer's JSON as they are.
    for refusal in StateReaders.Refusal.allCases {
        let json = try? JSONSerialization.jsonObject(with: Data(#"{"error":"\#(refusal.message)"}"#.utf8)) as? [String: String]
        check(json?["error"]?.isEmpty == false && json?["error"] == refusal.message, "\(refusal) says why, in words that JSON takes as they are")
    }
    check(StateReaders.Refusal.full.message.contains("16") && StateReaders.Refusal.full.message.contains("/v1/state"),
          "a reader too many is told how many read, and what to ask instead")

    return failures + stateReadersAtRandomFailures()
}

/// Thousands of steps in an order nobody thought of: whatever happens, a reader has one line under way
/// at most, no line tells it what it knows, and once all is quiet its last line is the state.
private func stateReadersAtRandomFailures() -> [String] {
    for seed in 1...20 as ClosedRange<UInt64> {
        var random = seed
        /// The same numbers in every run, so that a failure can be looked at.
        func pick(_ below: Int) -> Int {
            random = random &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((random >> 33) % UInt64(below))
        }
        /// A line without the settings, which send none by themselves.
        func told(_ line: Data?) -> NSDictionary? {
            var fields = line.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            fields?["submits"] = nil
            fields?["focus"] = nil
            return fields as NSDictionary?
        }
        let app = App()
        var readers = StateReaders()
        var last: [Int: Data] = [:], underWay: Set<Int> = []
        var signalsWaiting = 0
        var failure: String?
        func hand(_ line: Data, to id: Int) {
            if !underWay.insert(id).inserted { failure = "a second line is under way to one reader" }
            if let known = told(last[id]), known == told(line) { failure = "a line tells a reader what it knows" }
            if line != app.line { failure = "a line is not the state of its moment" }
            last[id] = line
        }
        func step(_ kind: Int) {
            switch kind {
            case 0:
                switch pick(6) {
                case 0: app.recording.toggle()
                case 1: app.speaking.toggle()
                case 2: app.muted.toggle()
                case 3: app.target = ["My Tool", "bundleid:com.apple.Terminal"][pick(2)]
                case 4: app.dictation = .init(writtenAt: Date(timeIntervalSince1970: Double(pick(3))), enter: pick(2) == 0)
                default: app.autoSubmit.toggle()
                }
                signalsWaiting += 1
            case 1 where signalsWaiting > 0:
                signalsWaiting -= 1
                for (id, line) in readers.changed(state: app.read) { hand(line, to: id) }
            case 2:
                guard let id = underWay.sorted().dropFirst(pick(max(underWay.count, 1))).first else { return }
                underWay.remove(id)
                if let line = readers.sent(id, state: app.read) { hand(line, to: id) }
            case 3 where pick(4) == 0:
                if let (id, line) = readers.joined(app) { hand(line, to: id) }
                if last.count > StateReaders.limit { failure = "more than \(StateReaders.limit) read" }
            case 4 where pick(8) == 0:
                guard let id = last.keys.sorted().dropFirst(pick(max(last.count, 1))).first else { return }
                readers.leave(id)
                last[id] = nil
                underWay.remove(id)
            default: return
            }
        }
        for n in 0..<2000 {
            step(pick(5))
            if let failure { return ["StateReaders at random: \(failure) (seed \(seed), step \(n))"] }
        }
        while signalsWaiting > 0 { step(1) }
        while !underWay.isEmpty, failure == nil { step(2) }
        for (id, line) in last where told(line) != told(app.line) {
            failure = failure ?? "all is quiet, and the last line of reader \(id) is not the state"
        }
        if last.isEmpty { failure = failure ?? "nobody is left to look at" }
        if let failure { return ["StateReaders at random: \(failure) (seed \(seed), at the end)"] }
    }
    return []
}
