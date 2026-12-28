import Foundation

/// The loudness of one microphone buffer: as a whole, and in blocks of `WaveLevels.blockSeconds`,
/// one bar of the overlay's wave each. A plain value of fixed size: the audio thread fills it and
/// hands it over without allocating.
public struct WaveBlocks: Equatable, Sendable {
    /// The most blocks one buffer gives. Apple's header says a tap's buffers are 100 to 400 ms;
    /// this is 640 ms. Of a longer one the newest are kept.
    public static let capacity = 32

    /// The whole buffer's RMS: what hands-free measures the room and the pauses with.
    public fileprivate(set) var rms: Float = 0
    public private(set) var count = 0
    private var values = SIMD32<Float>()

    public init() {}

    /// The RMS of one block, the oldest first.
    public subscript(index: Int) -> Float { values[index] }

    fileprivate mutating func append(_ value: Float) {
        values[count] = value
        count += 1
    }
}

/// Cuts what the microphone delivers into blocks of 20 ms, whatever the size of its buffers: what
/// is left at a buffer's end opens the next one's first block. One for each opened microphone,
/// used on its audio thread only.
public struct WaveCutter {
    private let blockFrames: Int
    /// The squares of the block that is not full yet, and how many frames it has.
    private var sum: Float = 0
    private var filled = 0

    /// `sampleRate` is that of an open microphone, never zero (`MicrophoneInput.isConnected`).
    public init(sampleRate: Double) {
        blockFrames = max(1, Int((sampleRate * WaveLevels.blockSeconds).rounded()))
    }

    public mutating func cut(_ samples: UnsafeBufferPointer<Float>) -> WaveBlocks {
        var blocks = WaveBlocks()
        guard !samples.isEmpty else { return blocks }
        var tooMany = (filled + samples.count) / blockFrames - WaveBlocks.capacity
        var total: Float = 0
        var index = 0
        while index < samples.count {
            let end = min(samples.count, index + blockFrames - filled)
            for i in index..<end {
                let square = samples[i] * samples[i]
                total += square
                sum += square
            }
            filled += end - index
            index = end
            guard filled == blockFrames else { break }
            if tooMany > 0 { tooMany -= 1 } else { blocks.append((sum / Float(blockFrames)).squareRoot()) }
            sum = 0
            filled = 0
        }
        blocks.rms = (total / Float(samples.count)).squareRoot()
        return blocks
    }
}

/// The levels the microphone's wave draws, 0…1, the newest last.
///
/// Through 2.2.0 there was one bar per microphone buffer. How fast the wave opened therefore
/// depended on the buffer size, and with the 100 ms that Apple's header names as the smallest it
/// took 0.85 s for a sudden loud sound to reach half height ("they open very slowly", the owner,
/// 26 Dec 2026).
public struct WaveLevels: Equatable, Sendable {
    /// Bars kept: the wave draws the newest that fit its width.
    public static let count = 50
    /// Sound per bar. It alone sets how fast the wave moves while something is recorded.
    public static let blockSeconds: TimeInterval = 0.02
    /// Blocks per bar while hands-free only listens for its start word: 100 ms of sound, one bar
    /// for each redraw of that state's slower clock. With 20 ms bars the row would jump five at a
    /// time, for hours.
    public static let listeningBlocks = 5
    /// The part of the way to a louder and to a quieter block that one bar goes: up at once, down
    /// more softly, or every short quiet between two syllables would cut the row.
    public static let rise: Float = 0.7
    /// By eye. From full to a tenth in 4 bars; 0.25 through 2.2.1, which took 9 (the owner, 28 Dec 2026:
    /// "can we also get the lines down a bit faster? like they are slow").
    public static let fall: Float = 0.45

    private struct Row: Equatable, Sendable {
        /// All bars, those of the last buffer that are not shown yet included.
        var bars = [Float](repeating: 0, count: WaveLevels.count + WaveBlocks.capacity)
        /// How many bars the last buffer brought.
        var latest = 0

        mutating func append(rms: Float) {
            let last = bars[bars.count - 1], target = level(rms: rms)
            bars.append(last + (target - last) * (target > last ? rise : fall))
            bars.removeFirst()
            latest += 1
        }
    }

    /// The same sound twice, in bars of one block and in bars of `listeningBlocks`.
    private var recording = Row()
    private var listening = Row()
    /// The squares of the blocks that do not fill a listening bar yet, and how many they are.
    private var sum: Float = 0
    private var held = 0
    /// When the last buffer came.
    private var arrived: TimeInterval = 0

    public init() {}

    /// Levels to be drawn as they are (`--render-overlay`).
    public init(showing levels: [Float]) {
        recording.bars += levels
        recording.bars.removeFirst(levels.count)
        listening = recording
    }

    /// The height of a block for its RMS. Full from 0.0083 (−41.6 dBFS): normal speech is.
    public static func level(rms: Float) -> Float { min(rms * 120, 1) }

    /// `now` is uptime, as in `shown(at:listening:)`.
    public mutating func append(_ blocks: WaveBlocks, at now: TimeInterval) {
        guard blocks.count > 0 else { return }
        recording.latest = 0
        listening.latest = 0
        for i in 0..<blocks.count {
            recording.append(rms: blocks[i])
            sum += blocks[i] * blocks[i]
            held += 1
            guard held == Self.listeningBlocks else { continue }
            listening.append(rms: (sum / Float(held)).squareRoot())
            sum = 0
            held = 0
        }
        arrived = now
    }

    /// The `count` bars to draw at `now`; `listening` while hands-free only listens. The last
    /// buffer's come one by one, as far apart as the sound they stand for, the first at once: with
    /// 100 ms buffers the wave would jump five bars at a time otherwise. When the next buffer is
    /// there, all of the ones before it are shown.
    public func shown(at now: TimeInterval, listening onlyListens: Bool = false) -> [Float] {
        let row = onlyListens ? listening : recording
        let seconds = onlyListens ? Self.blockSeconds * Double(Self.listeningBlocks) : Self.blockSeconds
        let released = now > arrived ? 1 + Int((now - arrived) / seconds) : 1
        let end = row.bars.count - max(0, row.latest - released)
        return Array(row.bars[(end - Self.count)..<end])
    }
}

/// How the wave narrows at its ends: the part of its height a bar gets.
public enum WaveTaper {
    /// Both ends rise from a dot over a fifth of the row (reading aloud).
    case symmetric
    /// The microphone's: the old side as above, the newest bar at half its height and full from
    /// the third on. Through 2.2.0 the newest sound was drawn as a dot and reached its full
    /// height seven bars later.
    case newestLast

    public func factor(at index: Int, of count: Int) -> Double {
        let place = Double(index) / Double(max(count - 1, 1))
        let old = min(place * 5, 1)
        switch self {
        case .symmetric: return min(old, (1 - place) * 5)
        case .newestLast: return min(old, 0.5 + 0.25 * Double(count - 1 - index))
        }
    }
}
