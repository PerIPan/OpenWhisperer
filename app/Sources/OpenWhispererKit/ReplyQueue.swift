import Foundation

/// The texts to be spoken, whoever asked: the one being spoken now and those waiting, in the order
/// they came. `TTSPlaybackController` (app) speaks them.
///
/// Every text has an id. `POST /v1/audio/play` hands it out and `POST /v1/audio/stop` takes it, so
/// a program can stop its own words and never another agent's.
///
/// `TTSHTTPServer` keeps a second one, for the WAVs that `POST /v1/audio/speech` makes.
public struct ReplyQueue: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public struct Item: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
        public let id: String
        public let text: String
        public let voice: String
        /// Who speaks, when the program that sent the text said so (`SpeakerName`).
        public let callerName: String?

        /// What a log or a file may hold of it: never the text, nor the name.
        public var description: String {
            "text \(id) (\(text.count) characters, \(callerName == nil ? "no name" : "with a name"))"
        }
        public var debugDescription: String { description }
    }

    /// Where a text was when it was removed.
    public enum Place: Sendable { case current, waiting }

    /// How many may wait behind the one being spoken. A caller looping `/v1/audio/play` would
    /// otherwise grow this without bound; barge-in empties it.
    public static let maxWaiting = 32

    /// What the caller of a text too many is told. Unlike the other "Not spoken" answers it allows
    /// a retry: there is room again as soon as one is over.
    public static let fullMessage =
        "Not spoken: \(maxWaiting) texts are already waiting to be spoken; try again when fewer are waiting."

    /// The text being spoken: from its first synthesis until its last sound.
    public private(set) var current: Item?
    public private(set) var waiting: [Item] = []
    /// The texts that were here when the trigger key went down, by id. Nil when no press is open.
    private var paused: Set<String>?

    public init() {}

    /// As `Item.description`: no text and no name.
    public var description: String {
        "now \(current?.description ?? "nothing"), \(waiting.count) waiting"
    }
    public var debugDescription: String { description }

    /// Nothing is spoken and nothing waits.
    public var isIdle: Bool { current == nil && waiting.isEmpty }
    public var isFull: Bool { waiting.count >= Self.maxWaiting }

    /// Queue `text` behind the others. Returns its id, or nil when the queue is full.
    public mutating func add(text: String, voice: String, callerName: String? = nil) -> String? {
        guard !isFull else { return nil }
        // Not a running number: a program can still hold an id from before the app was started
        // again, and that must not name somebody else's text.
        let item = Item(id: UUID().uuidString, text: text, voice: voice, callerName: callerName)
        waiting.append(item)
        return item.id
    }

    /// The current text is over: the next one becomes current. Nil when none waits.
    public mutating func next() -> Item? {
        current = waiting.isEmpty ? nil : waiting.removeFirst()
        return current
    }

    /// Remove one text and say where it was; nil when it is over or was never here. The others stay.
    public mutating func remove(id: String) -> Place? {
        if current?.id == id {
            current = nil
            return .current
        }
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return nil }
        waiting.remove(at: index)
        return .waiting
    }

    public mutating func removeAll() {
        current = nil
        waiting = []
    }

    // MARK: - The trigger key

    /// The trigger key is down and it is not known yet what the press is.
    public var isPaused: Bool { paused != nil }

    /// The trigger key went down in Hold-to-Talk. It may start a dictation, which interrupts the
    /// replies for good, or a shortcut (Ctrl+C), which must not cost one: nothing is removed until
    /// `goOn()` or `dropPaused()` says which. Through 2.1.2 the press itself emptied the queue.
    public mutating func pause() {
        paused = Set((waiting + [current].compactMap { $0 }).map(\.id))
    }

    /// The press was a shortcut: every text stays.
    public mutating func goOn() { paused = nil }

    /// The press was a dictation: the texts that were here when the key went down go, the ones
    /// that came since stay. True when the one being spoken was dropped.
    public mutating func dropPaused() -> Bool {
        guard let dropped = paused else { return false }
        paused = nil
        waiting.removeAll { dropped.contains($0.id) }
        guard let id = current?.id, dropped.contains(id) else { return false }
        current = nil
        return true
    }
}
