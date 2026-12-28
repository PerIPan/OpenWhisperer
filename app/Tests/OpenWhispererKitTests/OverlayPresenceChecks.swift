import Foundation
import OpenWhispererKit

/// Checks for the overlay's 2.2.0 rules: its face, when it is on screen, which dictations it
/// shows and how tall it may grow, and where it sits after a display change.
func overlayPresenceFailures() -> [String] {
    var failures: [String] = []
    func expect(_ condition: Bool, _ name: String, _ detail: String = "") {
        if !condition { failures.append("Overlay.\(name)\(detail.isEmpty ? "" : ": \(detail)")") }
    }

    // MARK: Face

    expect(OverlayFace.parse(nil) == .glass, "face.default", "glass is the default (owner, 26 Dec 2026)")
    expect(OverlayFace.parse(" themed\n") == .themed, "face.parse")
    expect(OverlayFace.parse("frosted") == .glass, "face.unknown", "an unknown value is the default")
    expect(OverlayFace.glass.shown(reduceTransparency: true) == .themed, "face.reduceTransparency",
           "Reduce transparency always gets the themed face")
    expect(OverlayFace.glass.shown(reduceTransparency: false) == .glass, "face.glassShown")
    expect(OverlayFace.themed.shown(reduceTransparency: false) == .themed, "face.themedShown")
    for face in OverlayFace.allCases {
        expect(OverlayFace.parse(face.rawValue) == face, "face.roundTrip.\(face.rawValue)")
        expect(!face.label.isEmpty, "face.label.\(face.rawValue)")
    }

    // MARK: On screen

    func shown(enabled: Bool = true, activeOnly: Bool = true, recording: Bool = false,
               transcribing: Bool = false, speaking: Bool = false, problem: Bool = false,
               fresh: Bool = false) -> Bool {
        OverlayPresence.isOnScreen(.init(enabled: enabled, activeOnly: activeOnly, recording: recording,
                                         transcribing: transcribing, speaking: speaking,
                                         problem: problem, freshText: fresh))
    }
    expect(!shown(), "presence.rest", "active only: nothing happens, nothing shown")
    expect(shown(recording: true), "presence.recording")
    expect(shown(transcribing: true), "presence.transcribing")
    expect(shown(speaking: true), "presence.speaking")
    expect(shown(problem: true), "presence.problem", "a message that needs the user is shown")
    expect(shown(fresh: true), "presence.fresh", "the text just typed stays to be read")
    expect(OverlayPresence.menuTitle(activeOnly: false) == "Show Overlay"
            && OverlayPresence.menuTitle(activeOnly: true) == "Show Overlay While Active",
           "presence.menuTitle", "the menu must say when an overlay that hides at rest is shown")
    expect(shown(activeOnly: false), "presence.always", "without the option it is always on screen")
    // Switched off is off, whatever happens.
    for activeOnly in [true, false] {
        expect(!shown(enabled: false, activeOnly: activeOnly, recording: true, transcribing: true,
                      speaking: true, problem: true, fresh: true),
               "presence.off.activeOnly=\(activeOnly)", "an overlay switched off never shows")
    }
    expect(OverlayPresence.linger(characters: 0) == 8, "presence.linger.short", "as long as \"Not typed\"")
    expect(OverlayPresence.linger(characters: 160) == 8, "presence.linger.160")
    expect(OverlayPresence.linger(characters: 300) == 15, "presence.linger.300", "20 characters a second")
    expect(OverlayPresence.linger(characters: 9_000) == 20, "presence.linger.long", "20 s at most")
    expect(OverlayPresence.linger(characters: -5) == 8, "presence.linger.negative")

    // MARK: Text rows

    expect(OverlayText.clampPinned(-1) == 0 && OverlayText.clampPinned(9) == OverlayText.maxPinned,
           "text.clamp")
    expect(OverlayText.defaultPinned == 0, "text.default",
           "with nothing stored the overlay is the wave only (owner: minimal by default)")
    expect(OverlayText.rows(pinned: 0, available: 5, newestIsFresh: false) == 0, "text.rows.none")
    expect(OverlayText.rows(pinned: 0, available: 5, newestIsFresh: true) == 1, "text.rows.fresh",
           "the dictation just typed shows even with no pinned row")
    expect(OverlayText.rows(pinned: 2, available: 5, newestIsFresh: true) == 2, "text.rows.pinned")
    expect(OverlayText.rows(pinned: 3, available: 1, newestIsFresh: false) == 1, "text.rows.few")
    expect(OverlayText.rows(pinned: 3, available: 0, newestIsFresh: true) == 0, "text.rows.empty")

    // Height: the text in full, up to half the screen, then it scrolls.
    let fits = OverlayText.area(measured: 120, chrome: 60, screenHeight: 900)
    expect(fits.height == 120 && !fits.scrolls, "text.area.fits", "got \(fits)")
    let capped = OverlayText.area(measured: 3_000, chrome: 60, screenHeight: 900)
    expect(capped.height == 390 && capped.scrolls, "text.area.capped",
           "half of 900 is 450, less 60 of wave: got \(capped)")
    let none = OverlayText.area(measured: 0, chrome: 60, screenHeight: 900)
    expect(none.height == 0 && !none.scrolls, "text.area.none", "got \(none)")
    // A screen so small that half of it is less than the wave still leaves room for one line.
    let tiny = OverlayText.area(measured: 500, chrome: 60, screenHeight: 100)
    expect(tiny.height == OverlayText.minimumArea && tiny.scrolls, "text.area.tiny", "got \(tiny)")
    // Near the top of the screen there is less room than half of it.
    let near = OverlayText.area(measured: 500, chrome: 60, screenHeight: 900, room: 200)
    expect(near.height == 140 && near.scrolls, "text.area.room", "got \(near)")

    // The edge that stays put: the one nearer its edge of the screen.
    let screenRect = OverlayPlacement.Rect(x: 0, y: 0, width: 1440, height: 875)
    expect(!OverlayPlacement.growsDown(.init(x: 1240, y: 20, width: 180, height: 44), in: screenRect),
           "place.growsUp", "at the bottom of the screen the overlay grows upward")
    expect(OverlayPlacement.growsDown(.init(x: 1240, y: 825, width: 180, height: 44), in: screenRect),
           "place.growsDown", "under the menu bar it grows downward, not behind the bar")
    expect(!OverlayPlacement.growsDown(.init(x: 0, y: 415.5, width: 180, height: 44), in: screenRect),
           "place.middle", "in the very middle it grows upward, as before")
    let pushed = OverlayPlacement.Rect(x: 0, y: 100, width: 180, height: 44)
    expect(OverlayPlacement.growsDown(.init(x: 0, y: 900, width: 180, height: 44), in: .init(x: 0, y: 100, width: 1440, height: 875))
           && !OverlayPlacement.growsDown(pushed, in: .init(x: 0, y: 100, width: 1440, height: 875)),
           "place.offsetScreen", "the rule reads the screen's own origin (a display above or beside the main one)")
    expect((0...3).map(OverlayText.pinnedOption) == ["None", "The last one", "The last 2", "The last 3"],
           "text.pinnedOption", "got \((0...3).map(OverlayText.pinnedOption))")
    let odd = OverlayText.area(measured: .nan, chrome: 60, screenHeight: 900)
    expect(odd.height == 0 && !odd.scrolls, "text.area.nan", "got \(odd)")

    // MARK: Placement

    let screen = OverlayPlacement.Rect(x: 0, y: 0, width: 1_440, height: 900)
    let inside = OverlayPlacement.Rect(x: 1_200, y: 20, width: 220, height: 84)
    expect(OverlayPlacement.kept(inside, in: screen) == inside, "place.inside", "a window on screen is not moved")
    let right = OverlayPlacement.kept(.init(x: 2_500, y: 20, width: 220, height: 84), in: screen)
    expect(right.x == 1_440 - 220 && right.y == 20, "place.right", "got \(right)")
    let below = OverlayPlacement.kept(.init(x: 100, y: -300, width: 220, height: 84), in: screen)
    expect(below.x == 100 && below.y == 0, "place.below", "got \(below)")
    let high = OverlayPlacement.kept(.init(x: 100, y: 880, width: 220, height: 84), in: screen)
    expect(high.y == 900 - 84, "place.high", "got \(high)")
    // Larger than the screen: the top left corner stays reachable (the wave and the grip are there).
    let huge = OverlayPlacement.kept(.init(x: 50, y: 50, width: 2_000, height: 1_200), in: screen)
    expect(huge.x == 0 && huge.y == 900 - 1_200, "place.huge", "got \(huge)")
    // A second display to the left has negative coordinates.
    let left = OverlayPlacement.Rect(x: -1_920, y: 0, width: 1_920, height: 1_080)
    let onLeft = OverlayPlacement.kept(.init(x: -2_500, y: 10, width: 220, height: 84), in: left)
    expect(onLeft.x == -1_920, "place.leftScreen", "got \(onLeft)")
    // The corner it starts in: bottom right, 20 points in.
    let corner = OverlayPlacement.bottomRight(width: 220, height: 84, in: screen)
    expect(corner.x == 1_440 - 220 - 20 && corner.y == 20, "place.corner", "got \(corner)")

    let origin = OverlayPlacement.parseOrigin(" 1200,20\n")
    expect(origin?.x == 1_200 && origin?.y == 20, "place.parse", "got \(String(describing: origin))")
    expect(OverlayPlacement.parseOrigin("-1900,40")?.x == -1_900, "place.parse.negative")
    for bad in ["", "12", "a,b", "1,2,3", "nan,4", "inf,4"] {
        expect(OverlayPlacement.parseOrigin(bad) == nil, "place.parse.bad", "\(bad) was accepted")
    }
    expect(OverlayPlacement.parseOrigin(nil) == nil, "place.parse.nil")
    expect(OverlayPlacement.originValue(x: 1_200.4, y: 19.6) == "1200,20", "place.value")

    // MARK: Badge

    func badge(_ recorder: OverlayBadge.Recorder, speaking: Bool = false, status: Bool = false,
               error: Bool = false) -> OverlayBadge {
        OverlayBadge.current(recorder: recorder, speaking: speaking, hasStatus: status, statusIsError: error)
    }
    expect(badge(.idle) == .idle, "badge.idle")
    expect(badge(.recording) == .recording, "badge.recording")
    expect(badge(.transcribing) == .transcribing, "badge.transcribing")
    expect(badge(.listening) == .listening, "badge.listening")
    expect(badge(.idle, speaking: true) == .speaking, "badge.speaking")
    expect(badge(.listening, speaking: true) == .listening, "badge.speakingWhileListening",
           "a reply during Hands-Free listening keeps the ear, as the wave did")
    expect(badge(.idle, status: true) == .loading, "badge.loading")
    expect(badge(.idle, status: true, error: true) == .problem, "badge.problem")
    expect(badge(.transcribing, status: true) == .loading, "badge.waitingForModel",
           "a dictation that waits for the model shows the model loading")
    expect(badge(.recording, speaking: true, status: true, error: true) == .recording, "badge.recordingFirst",
           "a recording in progress is shown whatever else is true")
    expect(Set(OverlayBadge.allCases.map(\.symbol)).count == OverlayBadge.allCases.count, "badge.symbols",
           "every state has its own symbol, so none is told by colour alone")

    // MARK: Size

    expect(OverlaySize.parse(nil) == OverlaySize.defaultSize, "size.nothingStored",
           "with nothing stored every copy gets the default")
    expect(OverlaySize.defaultSize.fileValue == "180x64", "size.default",
           "the default is the smallest size (owner): got \(OverlaySize.defaultSize.fileValue)")
    expect(OverlaySize.defaultSize.width <= 220 && OverlaySize.defaultSize.height <= 84, "size.minimal",
           "the default is no larger than 2.1's: got \(OverlaySize.defaultSize.fileValue)")

    // The grip's words.
    let labels = (0...OverlayText.maxPinned).map(OverlayText.pinnedLabel)
    if labels != ["No dictation stays in view", "The last dictation stays in view",
                  "The last 2 dictations stay in view", "The last 3 dictations stay in view"] {
        failures.append("OverlayText.pinnedLabel: \(labels)")
    }
    if OverlayText.pinnedLabel(9) != OverlayText.pinnedLabel(OverlayText.maxPinned)
        || OverlayText.pinnedLabel(-1) != OverlayText.pinnedLabel(0) {
        failures.append("OverlayText.pinnedLabel must clamp like clampPinned")
    }
    // Settings' words name the real times, and both plates stay inside what was checked.
    if !OverlayPresence.activeOnlyExplanation.contains("stays 8 to 20 seconds") {
        failures.append("OverlayPresence.activeOnlyExplanation must name linger's range: \(OverlayPresence.activeOnlyExplanation)")
    }
    if !OverlayText.pinnedSettingExplanation.contains("for 8 to 20 seconds") {
        failures.append("OverlayText.pinnedSettingExplanation must name linger's range: \(OverlayText.pinnedSettingExplanation)")
    }
    let lingerRange = "\(Int(OverlayPresence.linger(characters: 0))) to \(Int(OverlayPresence.linger(characters: .max))) seconds"
    for text in [OverlayPresence.activeOnlyExplanation, OverlayText.pinnedSettingExplanation] where !text.contains(lingerRange) {
        failures.append("Settings must say \(lingerRange), as linger(characters:) does: \(text)")
    }
    if [OverlayFace.settingLabel, OverlayFace.explanation, OverlayPresence.activeOnlyLabel,
        OverlayText.pinnedSettingLabel].contains(where: \.isEmpty) {
        failures.append("the overlay's Settings wording must not be empty")
    }
    // The two lines that stay on the page, each only while it applies.
    for face in OverlayFace.allCases {
        for reduced in [false, true] {
            let note = face.filledNote(reduceTransparency: reduced)
            let overruled = face.shown(reduceTransparency: reduced) != face
            expect((note != nil) == overruled, "face.filledNote.\(face.rawValue).reduced=\(reduced)",
                   "said only while the face drawn is not the one chosen: got \(note ?? "nothing")")
        }
    }
    expect(OverlayFace.glass.filledNote(reduceTransparency: true)?.contains("Reduce Transparency") == true,
           "face.filledNote.names", "it names the macOS setting that does it")
    expect(OverlayText.pinnedSettingNote(style: .wave) == nil, "text.pinnedSettingNote.wave",
           "with Wave the setting works, and nothing is said")
    for style in OverlayStyle.allCases where style != .wave {
        expect(OverlayText.pinnedSettingNote(style: style)?.contains("Wave") == true,
               "text.pinnedSettingNote.\(style.rawValue)", "a dimmed row says which style it needs")
    }
    for face in OverlayFace.allCases where !OverlayFace.explanation.contains(face.label) {
        failures.append("OverlayFace.explanation must name \(face.label), as the picker does")
    }
    if !(0.5...1).contains(OverlayFace.textPlateOpacity) || !(0.5...1).contains(OverlayFace.casingOpacity) {
        failures.append("the glass face's plates must stay between 0.5 and 1")
    }
    return failures
}
