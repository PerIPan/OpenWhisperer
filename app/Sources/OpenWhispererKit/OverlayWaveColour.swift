import Foundation

/// What the overlay's wave says by its colour (the owner, 28 Dec 2026: "the wave lines can be green on
/// speaking, red on recording, cleaner on what is happening").
public enum OverlayWaveState: Equatable, CaseIterable, Sendable {
    case rest, recording, transcribing, speaking, listening

    /// A recording comes first, as for the badge, then a transcription, then a text read aloud: in
    /// Hands-Free too, where the microphone stays open for "hold on". The start word is refused
    /// meanwhile, and `listening` says that the app waits for it.
    /// - Parameter reading: a reply or a voice preview is read aloud.
    public static func current(recorder: OverlayBadge.Recorder, reading: Bool) -> OverlayWaveState {
        switch recorder {
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .listening: return reading ? .speaking : .listening
        case .idle: return reading ? .speaking : .rest
        }
    }

    /// The state's colour at full strength, as the bars have it on glass. `OWThemeChecks` holds each
    /// at 3:1 on the casing in every theme. The bar under the wave that counts the pause of a Hands-Free
    /// recording has the recording's.
    public var colour: KeyPath<OWPalette, UInt32> {
        switch self {
        case .recording: return \.recording
        case .speaking: return \.speaking
        case .listening: return \.accentDeep
        case .transcribing, .rest: return \.inkSoft
        }
    }
}

/// The colours of the wave's bars, from the oldest to the newest: one on glass, a gradient on the
/// themed face. Which of the palette's they are is decided here; the overlay only draws them.
public struct OverlayWaveColour: Equatable {
    public struct Stop: Equatable {
        public let colour: KeyPath<OWPalette, UInt32>
        public let opacity: Double

        init(_ colour: KeyPath<OWPalette, UInt32>, _ opacity: Double = 1) {
            self.colour = colour
            self.opacity = opacity
        }
    }

    public let stops: [Stop]
    /// Of the whole row.
    public let opacity: Double

    public static func of(_ state: OverlayWaveState, face: OverlayFace) -> OverlayWaveColour {
        guard face == .themed else { return OverlayWaveColour(stops: [Stop(state.colour)], opacity: 1) }
        switch state {
        case .recording, .speaking:
            // Lighter at the old end, at full strength from the middle on.
            return OverlayWaveColour(stops: [Stop(state.colour, 0.55), Stop(state.colour), Stop(state.colour)], opacity: 1)
        case .listening:
            return OverlayWaveColour(stops: [Stop(\.accent), Stop(\.accentDeep), Stop(\.accent)], opacity: 1)
        case .transcribing, .rest:
            return OverlayWaveColour(stops: [Stop(\.inkFaint), Stop(\.inkSoft), Stop(\.inkFaint)],
                                     opacity: state == .rest ? 0.4 : 0.5)
        }
    }
}

public extension OverlayBadge {
    /// The state's colour for a sign outside the overlay, so that both say the same: the dot in
    /// Settings → Dictation. The app's own messages are not in it.
    static func colour(recorder: Recorder, reading: Bool) -> KeyPath<OWPalette, UInt32> {
        current(recorder: recorder, speaking: reading, hasStatus: false, statusIsError: false).colour(reading: reading)
    }

    /// The sign's colour: the wave's beside it while something is recorded, read aloud or listened for.
    /// In Hands-Free the ear stays while a text is read, since the microphone is open, and it is green
    /// as the wave is.
    func colour(reading: Bool) -> KeyPath<OWPalette, UInt32> {
        switch self {
        case .idle: return \.live
        case .recording: return OverlayWaveState.recording.colour
        case .transcribing, .loading: return \.warn
        case .speaking: return OverlayWaveState.speaking.colour
        case .listening: return OverlayWaveState.current(recorder: .listening, reading: reading).colour
        case .problem: return \.recording
        }
    }
}
