import Foundation

/// The decision core of `HotkeyManager`: turns "is the trigger key held?" observations and
/// presses of other keys and mouse buttons into hotkey events. Pure, so the stuck-recording
/// paths are unit-tested.
///
/// **Why it exists (issue #26, "hold-to-talk occasionally sticks in recording").** Hold-to-talk
/// starts recording on key *down*. The old manager also suppressed the release callback whenever
/// another key went down during the hold — correct for the toggle modes (Ctrl+C must not toggle
/// recording), fatal for hold-to-talk: Ctrl+C with Ctrl as the trigger started a recording on the
/// Ctrl press and then never delivered the release that stops it. The next Ctrl tap "unstuck" it
/// by stopping and transcribing everything captured since. Terminal users press Ctrl+C
/// constantly. Now a combo is its own event, `.combo`, so hold-to-talk can cancel the recording.
///
/// A second, independent cause stays possible: global event monitors receive nothing while
/// secure input is on (password fields, Secure Keyboard Entry), so a release landing in that
/// window is never seen. `poll(held:)` recovers it from the live modifier state.
public struct HotkeyStateMachine: Sendable, Equatable {
    public enum Event: Sendable, Equatable {
        /// The trigger key went down. Hold-to-talk starts recording here.
        case down
        /// The trigger key was released with nothing else pressed during the hold.
        case up
        /// The trigger key was released after the mouse was used later in the hold than
        /// `mouseShortcutWindow`. Hold-to-talk finishes its dictation as on `up`; for the toggle
        /// modes the hold was no tap.
        case upAfterMouse
        /// Another key went down while the trigger was held, or the mouse was used right after
        /// the press: it belonged to a shortcut (Ctrl+C, Ctrl+click), not to dictation.
        /// Reported once per hold; the release that follows reports nothing, so the toggle modes
        /// never fire on it.
        case combo
    }

    /// How many consecutive "not held" polls count as a missed release. Two, so a single stale
    /// read can never cut a dictation off mid-sentence; at the manager's 0.25 s interval a
    /// genuinely missed release is recovered within about half a second.
    public static let pollMissesForRelease = 2

    /// How long after the press, in seconds, a click or a scroll still makes a shortcut. Later
    /// the user is dictating and points at something: cancelling then would lose every word.
    public static let mouseShortcutWindow = 1.0

    /// Scroll events closer together than this, in seconds, are one movement.
    public static let scrollPause = 0.3

    /// In the user data field of every key event Open Whisperer posts. Such a key is typed text or
    /// Return, not a key of the user's; a real key has 0 there.
    public static let ownKeyMark: Int64 = 0x4F57_6B65_7973  // "OWkeys"

    public private(set) var isDown = false
    public private(set) var wasCombo = false
    private var pollMisses = 0
    private var mouseUsed = false
    private var pressedAt = -Double.infinity
    private var lastScroll = -Double.infinity
    private var scrollBegan = -Double.infinity

    public init() {}

    /// A modifier-change event reported whether the trigger key is now held. Every `time` is in
    /// seconds, on one clock.
    public mutating func keyState(held: Bool, at time: Double) -> Event? {
        if held && !isDown {
            isDown = true
            wasCombo = false
            pollMisses = 0
            mouseUsed = false
            pressedAt = time
            return .down
        }
        if !held && isDown {
            return release()
        }
        return nil
    }

    /// A non-modifier key went down. `mark`: what is in its event's user data field.
    public mutating func otherKeyDown(mark: Int64 = 0) -> Event? {
        guard isDown, !wasCombo, mark != Self.ownKeyMark else { return nil }
        wasCombo = true
        return .combo
    }

    /// A mouse button went down.
    public mutating func mouseDown(at time: Double) -> Event? {
        guard isDown, !wasCombo, time >= pressedAt else { return nil }
        if time - pressedAt <= Self.mouseShortcutWindow { return otherKeyDown() }
        mouseUsed = true
        return nil
    }

    /// Something was scrolled. A trackpad goes on scrolling by itself after a flick
    /// (`isMomentum`) and reports fingers that only rest on it (no distance), and a wheel can
    /// still be turning from before the press: none is meant for the trigger key, and each would
    /// cancel a real dictation.
    public mutating func scrolled(deltaX: Double, deltaY: Double, isMomentum: Bool, at time: Double) -> Event? {
        guard !isMomentum, deltaX != 0 || deltaY != 0 else { return nil }
        if time - lastScroll > Self.scrollPause { scrollBegan = time }
        lastScroll = time
        return scrollBegan >= pressedAt ? mouseDown(at: time) : nil
    }

    /// The live modifier state, read while the key is believed held. Only ever *releases*: a
    /// poll that sees the key held, or arrives after the release event already landed, does
    /// nothing — a poll must never start a recording.
    public mutating func poll(held: Bool) -> Event? {
        guard isDown else { return nil }
        if held {
            pollMisses = 0
            return nil
        }
        pollMisses += 1
        guard pollMisses >= Self.pollMissesForRelease else { return nil }
        return release()
    }

    /// Forget any hold in progress (the trigger key changed).
    public mutating func reset() {
        isDown = false
        wasCombo = false
        pollMisses = 0
        mouseUsed = false
    }

    private mutating func release() -> Event? {
        let event: Event? = wasCombo ? nil : mouseUsed ? .upAfterMouse : .up
        reset()
        return event
    }
}
