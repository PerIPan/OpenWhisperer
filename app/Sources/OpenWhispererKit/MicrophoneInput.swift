import Foundation

/// Whether there is a microphone to record from.
public enum MicrophoneInput {
    public static let notConnected = "No microphone is connected."

    /// `channels` and `sampleRate` are those of the hardware: the input node's *input* format.
    /// Its output format looks usable even on a Mac without any input device.
    public static func isConnected(channels: UInt32, sampleRate: Double) -> Bool {
        channels > 0 && sampleRate > 0
    }
}

/// When to open the microphone again after the input changed (AirPods connected, a USB
/// microphone unplugged) or the Mac woke up. The new input is often not ready at once, so one
/// failure proves nothing; and opening it can change it again, so the tries are counted whether
/// they succeed or not.
public struct MicrophoneRecovery: Equatable, Sendable {
    public static let firstDelay: TimeInterval = 0.2
    public static let delay: TimeInterval = 0.5
    /// About 2.7 s in all: until then the user speaks to nobody.
    public static let limit = 6
    /// A microphone that stayed open this long works: the next change starts a new count.
    public static let settled: TimeInterval = 5

    private var tries = 0
    private var lastTry: TimeInterval = 0

    public init() {}

    /// Seconds to wait before the next try, or nil to give up. `now` is uptime.
    public mutating func nextTry(at now: TimeInterval) -> TimeInterval? {
        if now - lastTry > Self.settled { tries = 0 }
        guard tries < Self.limit else { return nil }
        tries += 1
        lastTry = now
        return tries == 1 ? Self.firstDelay : Self.delay
    }
}
