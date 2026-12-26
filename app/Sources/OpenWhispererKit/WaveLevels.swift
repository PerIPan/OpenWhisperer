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

/// The levels the recording wave draws, 0…1, the newest last.
///
/// Through 2.2.0 there was one bar per microphone buffer. How fast the wave opened therefore
/// depended on the buffer size, and with the 100 ms that Apple's header names as the smallest it
/// took 0.85 s for a sudden loud sound to reach half height ("they open very slowly", the owner,
/// 26 Dec 2026).
public struct WaveLevels: Equatable, Sendable {
    /// Bars kept: the wave draws the newest that fit its width.
    public static let count = 50
    /// Sound per bar. It alone sets how fast the wave moves.
    public static let blockSeconds: TimeInterval = 0.02
    /// The part of the way to a louder and to a quieter block that one bar goes: up at once, down
    /// softly, or the wave would flicker between syllables.
    public static let rise: Float = 0.7
    public static let fall: Float = 0.25

    /// All bars, those of the last buffer that are not shown yet included.
    private var bars = [Float](repeating: 0, count: count + WaveBlocks.capacity)
    /// How many bars the last buffer brought, and when.
    private var latest = 0
    private var arrived: TimeInterval = 0

    public init() {}

    /// Levels to be drawn as they are (`--render-overlay`).
    public init(showing levels: [Float]) {
        bars += levels
        bars.removeFirst(levels.count)
    }

    /// The height of a block for its RMS. Full from 0.0083 (−41.6 dBFS): normal speech is.
    public static func level(rms: Float) -> Float { min(rms * 120, 1) }

    /// `now` is uptime, as in `shown(at:)`.
    public mutating func append(_ blocks: WaveBlocks, at now: TimeInterval) {
        guard blocks.count > 0 else { return }
        var level = bars[bars.count - 1]
        for i in 0..<blocks.count {
            let target = Self.level(rms: blocks[i])
            level += (target - level) * (target > level ? Self.rise : Self.fall)
            bars.append(level)
        }
        bars.removeFirst(blocks.count)
        latest = blocks.count
        arrived = now
    }

    /// The `count` bars to draw at `now`. The last buffer's come one every `blockSeconds`, the
    /// first at once: with 100 ms buffers the wave would jump five bars at a time otherwise. When
    /// the next buffer is there, all of the ones before it are shown.
    public func shown(at now: TimeInterval) -> [Float] {
        let released = now > arrived ? 1 + Int((now - arrived) / Self.blockSeconds) : 1
        let end = bars.count - max(0, latest - released)
        return Array(bars[(end - Self.count)..<end])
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
