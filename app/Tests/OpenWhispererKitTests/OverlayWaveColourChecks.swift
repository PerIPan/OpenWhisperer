import Foundation
import OpenWhispererKit

/// What the wave says by its colour (the owner, 28 Dec 2026): red while recording, green while a text is
/// read aloud, the theme's gold only while Hands-Free waits for its start word. That each can be told
/// from its ground in every theme is in `owThemeFailures`.
func overlayWaveColourFailures() -> [String] {
    var failures: [String] = []
    typealias Colour = KeyPath<OWPalette, UInt32>

    // Which state the colour is for.
    let states: [(OverlayBadge.Recorder, Bool, OverlayWaveState)] = [
        (.idle, false, .rest), (.idle, true, .speaking),
        (.recording, false, .recording), (.recording, true, .recording),
        (.transcribing, false, .transcribing), (.transcribing, true, .transcribing),
        // The start word is refused while a text is read, so nothing waits for it.
        (.listening, false, .listening), (.listening, true, .speaking),
    ]
    for (recorder, reading, want) in states {
        let got = OverlayWaveState.current(recorder: recorder, reading: reading)
        if got != want { failures.append("OverlayWaveState.current(\(recorder), reading \(reading)) is \(got), not \(want)") }
    }

    // Which of the palette's colours each state has.
    let colours: [OverlayWaveState: Colour] = [
        .recording: \.recording, .speaking: \.speaking, .listening: \.accentDeep, .transcribing: \.inkSoft, .rest: \.inkSoft,
    ]
    let gold: Set<Colour> = [\.accent, \.accentDeep, \.onAccent]
    for state in OverlayWaveState.allCases {
        if state.colour != colours[state] { failures.append("OverlayWaveState.\(state) has the colour \(state.colour)") }
        let glass = OverlayWaveColour.of(state, face: .glass), themed = OverlayWaveColour.of(state, face: .themed)
        if glass.stops.map(\.colour) != [state.colour] || glass.stops.map(\.opacity) != [1] || glass.opacity != 1 {
            failures.append("OverlayWaveColour.\(state) on glass must be the state's colour alone, at full strength: got \(glass)")
        }
        if themed.stops.count != 3 {
            failures.append("OverlayWaveColour.\(state) on the themed face must be a gradient of three: got \(themed)")
        }
        for (face, drawn) in [("glass", glass), ("the themed face", themed)] {
            let hasGold = drawn.stops.contains { gold.contains($0.colour) }
            if hasGold != (state == .listening) {
                failures.append("OverlayWaveColour.\(state) on \(face): the theme's gold is for Hands-Free listening, and for nothing else")
            }
        }
    }
    for state in [OverlayWaveState.recording, .speaking] {
        let themed = OverlayWaveColour.of(state, face: .themed)
        let strength = themed.stops.map(\.opacity)
        if Set(themed.stops.map(\.colour)) != [state.colour] || themed.opacity != 1
            || strength.first != 0.55 || strength.dropFirst().contains(where: { $0 != 1 }) {
            failures.append("OverlayWaveColour.\(state) on the themed face must be the state's own colour, lighter at the old end only: got \(themed)")
        }
    }
    // As they were: Hands-Free listening, transcribing and rest.
    let kept: [(OverlayWaveState, [Colour], Double)] = [
        (.listening, [\.accent, \.accentDeep, \.accent], 1),
        (.transcribing, [\.inkFaint, \.inkSoft, \.inkFaint], 0.5),
        (.rest, [\.inkFaint, \.inkSoft, \.inkFaint], 0.4),
    ]
    for (state, want, opacity) in kept {
        let themed = OverlayWaveColour.of(state, face: .themed)
        if themed.stops.map(\.colour) != want || themed.opacity != opacity || themed.stops.contains(where: { $0.opacity != 1 }) {
            failures.append("OverlayWaveColour.\(state) on the themed face must stay as it was: got \(themed)")
        }
    }

    // The badge says it with the wave: the same colour beside it, whatever the two are told.
    for recorder in [OverlayBadge.Recorder.idle, .recording, .transcribing, .listening] {
        for reading in [false, true] {
            let badge = OverlayBadge.current(recorder: recorder, speaking: reading, hasStatus: false, statusIsError: false)
            let wave = OverlayWaveState.current(recorder: recorder, reading: reading)
            let agree: Bool = [.recording, .speaking, .listening].contains(wave)
            if agree, badge.colour(reading: reading) != wave.colour {
                failures.append("The badge \(badge) is \(badge.colour(reading: reading)) beside a wave of \(wave.colour) (\(recorder), reading \(reading))")
            }
        }
    }
    let badges: [(OverlayBadge, Colour)] = [(.idle, \.live), (.recording, \.recording), (.transcribing, \.warn), (.loading, \.warn),
                                            (.speaking, \.speaking), (.listening, \.accentDeep), (.problem, \.recording)]
    for (badge, want) in badges where badge.colour(reading: badge == .speaking) != want {
        failures.append("The badge \(badge) is \(badge.colour(reading: badge == .speaking)), not \(want)")
    }
    // Outside the overlay (the dot in Settings → Dictation) a state has the colour it has here.
    let outside: [(OverlayBadge.Recorder, Bool, Colour)] = [
        (.idle, false, \.live), (.idle, true, \.speaking), (.recording, false, \.recording), (.recording, true, \.recording),
        (.transcribing, false, \.warn), (.transcribing, true, \.warn), (.listening, false, \.accentDeep), (.listening, true, \.speaking),
    ]
    for (recorder, reading, want) in outside {
        let got = OverlayBadge.colour(recorder: recorder, reading: reading)
        if got != want { failures.append("OverlayBadge.colour(recorder: \(recorder), reading: \(reading)) is \(got), not \(want)") }
    }
    return failures
}
