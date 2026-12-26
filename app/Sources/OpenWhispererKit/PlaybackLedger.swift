import Foundation

/// The clips the playback engine was handed and has not heard to their end, in order.
///
/// Every clip has an id, and only a completion with a current id counts. `AVAudioPlayerNode.stop()`
/// also completes the clips it throws away: through 2.1.1 those were subtracted from a plain count
/// that a device change had already zeroed, so it went negative and "Speaking…" was wrong for
/// every later reply.
public struct PlaybackLedger<Clip> {
    public struct Entry {
        public let id: Int
        public let clip: Clip
    }

    public private(set) var entries: [Entry] = []
    /// Replays since a clip last played to its end.
    private var replays = 0
    private var lastID = 0

    public init() {}

    /// Nothing scheduled, nothing playing.
    public var isEmpty: Bool { entries.isEmpty }

    /// Replaying gets nowhere: an output that changes again at each start would repeat the same
    /// words forever.
    public var isStuck: Bool { replays >= 5 }

    public mutating func add(_ clip: Clip) -> Entry {
        lastID += 1
        let entry = Entry(id: lastID, clip: clip)
        entries.append(entry)
        return entry
    }

    /// A clip played to its end; true when it was the last one.
    public mutating func played(_ id: Int) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        entries.remove(at: index)
        replays = 0
        return entries.isEmpty
    }

    /// The output went away. The clips stay, the one being heard included, under new ids: what the
    /// player still reports for the old ones no longer counts.
    public mutating func interrupted() {
        let clips = entries.map(\.clip)
        entries = []
        for clip in clips { _ = add(clip) }
    }

    /// The clips to schedule again, in order. `isRetry`: because the output went away. After a
    /// pause it is false: how often the user presses a shortcut says nothing about the output.
    public mutating func replay(isRetry: Bool = true) -> [Entry] {
        if isRetry { replays += 1 }
        return entries
    }

    public mutating func removeAll() {
        entries = []
        replays = 0
    }
}
