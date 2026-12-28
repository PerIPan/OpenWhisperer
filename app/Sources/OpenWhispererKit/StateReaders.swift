import Foundation

/// Who reads the stream of `GET /v1/events`, and what each reader is sent: what `GET /v1/state` would
/// answer, as one line, at once and again at each change. It knows no sockets: `TTSHTTPServer` (app)
/// sends the lines and says when one is gone.
///
/// - **A signal carries no value, it says "look again".** The state is read when the line is made and
///   compared with what that reader was sent last. So a line is never older than the one before it,
///   and a signal too many sends nothing.
/// - **At most one line is under way per reader,** the first one included. What changes meanwhile goes
///   out as one line, with the state of the moment that line is made. A reader that never reads costs
///   the app one line of memory and its place, so a slow one needs no limit and no timer.
///
/// **Threads.** Not safe on two at once, and not `Sendable` for that reason. The server is to keep it
/// as it keeps `wavClients`: a private property, used on its own serial queue (`tts.http.server`) only.
/// - A request, and every callback of its connection (`receive`, the end of a `send`), is on that queue
///   already: `accept` starts each connection on it.
/// - A signal comes from the main thread or from the player, and the server's `stop()` from the main
///   thread: both reach it through `queue.async`. A value is stored before its signal is posted and the
///   state is read after the hop, so the line has that value or a newer one. A reader that joins while
///   `stop()` is on its way there is closed with the others.
/// - `state` is called before the method returns, on the same queue. It only reads, waits for no other
///   thread, and never uses this value: Swift ends the app for that.
public struct StateReaders {
    /// How many may read at once. A stream has no time limit, unlike every other request, so a program
    /// that opens one after the other would hold ever more connections.
    public static let limit = 16

    /// Why a reader is not taken. Never answered with 200: a program that takes the refusal for the
    /// stream stops asking `/v1/state` and hears nothing.
    public enum Refusal: Error, Equatable, Sendable, CaseIterable {
        case full, stopped

        public var message: String {
            switch self {
            case .full: return "\(StateReaders.limit) connections already read this stream; ask /v1/state instead, and try again in a minute"
            case .stopped: return "the server is stopping"
            }
        }
    }

    private struct Reader {
        /// What its newest line says.
        var last: StateReport
        /// That line is not gone yet.
        var isUnderWay = true
        /// A signal came meanwhile.
        var looksAgain = false
    }

    /// By a running number that is never used twice: the end of a send can come after its reader has
    /// left, and must not count for the one that took the place.
    private var readers: [Int: Reader] = [:]
    private var lastID = 0
    private var isStopped = false

    public init() {}

    /// A reader has asked for the stream. Its first line is under way from now on.
    public mutating func join(state: () -> StateReport) -> Result<(id: Int, line: Data), Refusal> {
        guard !isStopped else { return .failure(.stopped) }
        guard readers.count < Self.limit else { return .failure(.full) }
        lastID += 1
        let now = state()
        readers[lastID] = Reader(last: now)
        return .success((lastID, Self.line(now)))
    }

    /// A signal: something may have changed. The lines to send now, by reader. The state is read once
    /// for all of them, and not at all when nobody reads or every reader has a line under way.
    public mutating func changed(state: () -> StateReport) -> [Int: Data] {
        var free: [Int] = []
        for (id, reader) in readers {
            if reader.isUnderWay { readers[id]?.looksAgain = true } else { free.append(id) }
        }
        guard !free.isEmpty else { return [:] }
        let now = state()
        var lines: [Int: Data] = [:]
        for id in free { lines[id] = nextLine(for: id, now) }
        return lines
    }

    /// The line under way to this reader is gone. The next one, when a signal came meanwhile and the
    /// state is not what it was sent. For a send that failed call `leave` instead.
    public mutating func sent(_ id: Int, state: () -> StateReport) -> Data? {
        guard let reader = readers[id] else { return nil }
        readers[id] = Reader(last: reader.last, isUnderWay: false)
        return reader.looksAgain ? nextLine(for: id, state()) : nil
    }

    /// The reader's connection has ended: its place is free. It may be told more than once.
    public mutating func leave(_ id: Int) {
        readers[id] = nil
    }

    /// The server stops, for good: a server that starts again is a new one. Returns the readers whose
    /// connections are to be closed. Who asks from now on is refused.
    public mutating func stop() -> [Int] {
        isStopped = true
        defer { readers = [:] }
        return Array(readers.keys)
    }

    private mutating func nextLine(for id: Int, _ now: StateReport) -> Data? {
        guard let last = readers[id]?.last, now.isNews(after: last) else { return nil }
        readers[id] = Reader(last: now)
        return Self.line(now)
    }

    /// JSON has no line break of its own: one inside a name is escaped.
    private static func line(_ state: StateReport) -> Data { state.json + Data("\n".utf8) }
}
