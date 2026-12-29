import Foundation

/// The overlay's face (`overlay_face` flat file).
///
/// Glass is the default since 2.2.0 (owner, 26 Dec 2026). It was tried on 17 Jul 2026 and
/// reverted the same day, because the LED colours did not read over dark backdrops through plain
/// glass; the themed face stays a choice for that reason.
public enum OverlayFace: String, CaseIterable, Equatable {
    /// See-through: the system's glass on macOS 26 and later, a light blur before.
    case glass
    /// The selected theme's page colour, nearly opaque (the face through 2.1).
    case themed

    public static let defaultFace: OverlayFace = .glass

    /// Trims and parses a raw pref-file string; anything unrecognized is the default.
    public static func parse(_ raw: String?) -> OverlayFace {
        guard let raw else { return defaultFace }
        return OverlayFace(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines)) ?? defaultFace
    }

    /// The face that is drawn. "Reduce transparency" (System Settings, Accessibility, Display)
    /// always gets the themed one: a see-through window is what that setting switches off.
    public func shown(reduceTransparency: Bool) -> OverlayFace {
        reduceTransparency ? .themed : self
    }

    /// The name in Settings.
    public var label: String {
        switch self {
        case .glass: return "Glass"
        case .themed: return "Theme colour"
        }
    }

    /// The picker's label in Settings.
    public static let settingLabel = "Overlay face"
    /// Behind the info icon next to that label.
    public static let explanation = "Glass shows what is behind the overlay; text and wave sit on plates of the theme's colour. "
        + "Theme colour fills the whole overlay. With Reduce Transparency on in macOS, the overlay is always filled."

    /// Under the picker, on the page itself, while the face drawn is not the one chosen: Glass
    /// selected above a filled overlay reads as a fault to whoever does not open the icon.
    public func filledNote(reduceTransparency: Bool) -> String? {
        shown(reduceTransparency: reduceTransparency) == self
            ? nil : "The overlay is filled: Reduce Transparency is on in macOS."
    }

    /// On glass, the opacity of the plate of the page colour under text. Set from pictures
    /// drawn without the glass's blur (`--render-overlay`), over a page of sharp text: at 0.72
    /// the page behind showed through the dictation and both were hard to read; at 0.90 the
    /// dictation reads over a white, a black and a coloured page. Reading must not depend on a
    /// blur. `OWThemeChecks` holds ink at 4.5:1 over black and over white in every theme.
    public static let textPlateOpacity: Double = 0.90
    /// On glass, the opacity of the casing of the page colour around the wave's bars and the
    /// grip: 3:1 or more for the bars, same check.
    public static let casingOpacity: Double = 0.86
    /// By eye: the dark plate LED Bars, Graph and Curtain keep on glass (their colours were made for a
    /// dark face; on plain glass they failed on 17 Jul 2026).
    public static let analyzerPlateOpacity: Double = 0.90

    /// The filled face's opacity, over a blur. A light page needs to sit almost opaquely: the blur is a
    /// dark material in both appearances, so at the original 0.75 it dominated and every light theme
    /// came out the same muddy grey rather than its own colour.
    public static func filledOpacity(lightPage: Bool) -> Double { lightPage ? 0.94 : 0.75 }

    /// What LED Bars, Graph and Curtain stand on, in a light window and in a dark one: `page` is the
    /// ground, and `ink` is what a line of text takes there (`OWThemeChecks`: 4.5:1). On glass that is
    /// their dark plate, in every theme. The filled face has the theme's own page, but Cream keeps its
    /// historic smoked-dark instrument face in both appearances.
    public func ground(theme: OWTheme) -> (light: OWPalette, dark: OWPalette) {
        let smoked = OWTheme.cream.palettes.dark
        return self == .glass || theme == .cream ? (smoked, smoked) : theme.palettes
    }
}

/// Whether the overlay is on screen.
public enum OverlayPresence {
    /// Seconds the text of a dictation stays after it was typed, when it is not a pinned row:
    /// 8 s, as "Not typed: …" stays, and more for longer text at 20 characters a second, an
    /// unhurried reading pace; 20 s at most.
    public static func linger(characters: Int) -> TimeInterval {
        min(20, max(8, Double(max(characters, 0)) / 20))
    }
    /// That time in words, for both explanations that name it: "8 to 20 seconds".
    static let lingerRange = "\(Int(linger(characters: 0))) to \(Int(linger(characters: .max))) seconds"

    /// The menubar item that switches the overlay on and off. With "Show only while active" on, its
    /// checkmark stands beside an overlay that is mostly not there, so the title says when it is.
    public static func menuTitle(activeOnly: Bool) -> String {
        activeOnly ? "Show Overlay While Active" : "Show Overlay"
    }

    /// "Show only while active", in Settings; the explanation is behind the info icon next to it.
    public static let activeOnlyLabel = "Show only while active"
    public static let activeOnlyExplanation = "Hidden at rest. Shown while recording, transcribing and reading aloud, "
        + "and for messages. The text of a dictation stays \(lingerRange)."

    /// Seconds it stays after the pointer left it, when the time above ran out under the pointer.
    public static let lingerAfterHover: TimeInterval = 3
    /// A recording shows the overlay only after this long, so a shortcut with the trigger key
    /// (Ctrl+C with Ctrl as the key starts and cancels a recording) does not flash it. It takes the
    /// name of who speaks away after the same time, for the same key (`OverlaySpeaker.shown`).
    public static let appearDelayForRecording: TimeInterval = 0.2
    /// Seconds it stays after a reply ended, and after a transcription that typed nothing.
    public static let graceAfterReply: TimeInterval = 1.5
    public static let graceAfterTranscribing: TimeInterval = 1
    /// With "Show only while active": how long the overlay shows itself when it is switched on
    /// or its style is picked. Without it, Show Overlay would seem to do nothing, and there
    /// would be nothing to drag into place.
    public static let graceAfterSwitchedOn: TimeInterval = 3

    public struct Inputs: Equatable {
        /// The overlay is switched on (Settings, or Show Overlay in the menu).
        public var enabled: Bool
        /// "Show only while active".
        public var activeOnly: Bool
        public var recording: Bool
        public var transcribing: Bool
        /// A reply, or a voice preview, is read aloud.
        public var speaking: Bool
        /// A message that needs the user: "Not typed: …", Hands-Free off, the speech model failed.
        public var problem: Bool
        /// The text of the last dictation is still shown to be read.
        public var freshText: Bool

        public init(enabled: Bool, activeOnly: Bool, recording: Bool, transcribing: Bool,
                    speaking: Bool, problem: Bool, freshText: Bool) {
            self.enabled = enabled
            self.activeOnly = activeOnly
            self.recording = recording
            self.transcribing = transcribing
            self.speaking = speaking
            self.problem = problem
            self.freshText = freshText
        }
    }

    /// Switched off is off. Otherwise always, or with "Show only while active" only while there
    /// is something to see. Listening for the Hands-Free start word is not activity: the
    /// microphone is open for hours then.
    public static func isOnScreen(_ i: Inputs) -> Bool {
        guard i.enabled else { return false }
        guard i.activeOnly else { return true }
        return i.recording || i.transcribing || i.speaking || i.problem || i.freshText
    }
}

/// The dictations under the wave: how many, and how much room they get.
public enum OverlayText {
    /// The most rows the resize grip pins.
    public static let maxPinned = 3

    public static func clampPinned(_ n: Int) -> Int { max(0, min(maxPinned, n)) }

    /// The rows kept in view until the grip says otherwise: none, the wave only (owner, 26 Dec
    /// 2026: "by default should be minimal size"). Through 2.1 it was three.
    public static let defaultPinned = 0

    /// How many of the `available` dictations are shown: the pinned rows, and at least the newest
    /// while it is fresh.
    public static func rows(pinned: Int, available: Int, newestIsFresh: Bool) -> Int {
        min(max(available, 0), max(clampPinned(pinned), newestIsFresh ? 1 : 0))
    }

    /// What the grip has set, in words: shown while it is dragged, since with no dictation yet
    /// nothing else changes.
    public static func pinnedLabel(_ pinned: Int) -> String {
        switch clampPinned(pinned) {
        case 0: return "No dictation stays in view"
        case 1: return "The last dictation stays in view"
        case let n: return "The last \(n) dictations stay in view"
        }
    }

    /// The same choice in Settings → Dictation, where the row's label says what is chosen.
    public static func pinnedOption(_ n: Int) -> String {
        switch clampPinned(n) {
        case 0: return "None"
        case 1: return "The last one"
        default: return "The last \(clampPinned(n))"
        }
    }

    public static let pinnedSettingLabel = "Dictations kept in view"
    /// Behind the info icon next to that label.
    public static let pinnedSettingExplanation = "Wave only. The text of a dictation is shown under the wave for "
        + "\(OverlayPresence.lingerRange); the ones kept stay. The grip at the overlay's top edge sets the same."

    /// Under that row, on the page itself: why it is dimmed. Nil with Wave, where the setting works.
    public static func pinnedSettingNote(style: OverlayStyle) -> String? {
        style == .wave ? nil : "Only the Wave overlay shows the text of a dictation."
    }

    /// The least the text area gets when the screen leaves less: about one line.
    public static let minimumArea: Double = 24

    /// The part of the screen's visible height the whole overlay may take.
    public static let screenShare: Double = 0.5

    /// The height of the text area for text that measures `measured`, under `chrome` points of
    /// wave: the text in full, until the overlay would pass half the screen; then it scrolls.
    /// `room` is the distance from the window's edge that stays put to the screen's far edge
    /// (`OverlayPlacement.growsDown`): the overlay never grows past it.
    public static func area(measured: Double, chrome: Double, screenHeight: Double,
                            room: Double = .infinity) -> (height: Double, scrolls: Bool) {
        guard measured.isFinite, measured > 0 else { return (0, false) }
        let cap = min((screenHeight * screenShare).rounded(.down), room)
        let room = max(minimumArea, cap - chrome)
        return measured <= room ? (measured, false) : (room, true)
    }
}

/// Where the overlay sits. Coordinates as AppKit's: the origin is the bottom left corner.
public enum OverlayPlacement {
    public struct Rect: Equatable {
        public var x: Double, y: Double, width: Double, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x; self.y = y; self.width = width; self.height = height
        }
        var maxX: Double { x + width }
        var maxY: Double { y + height }
    }

    /// Distance from the screen's edges where the overlay first appears.
    public static let margin: Double = 20

    /// Which edge stays put while the overlay grows, for text or for the line that says who
    /// speaks: the one nearer its edge of the screen. At the bottom of the screen it grows upward;
    /// parked under the menu bar it grows downward, where growing upward would put the wave behind the
    /// bar.
    public static func growsDown(_ frame: Rect, in visible: Rect) -> Bool {
        (visible.maxY - frame.maxY) < (frame.y - visible.y)
    }

    /// The bottom right corner of `visible`, `margin` in.
    public static func bottomRight(width: Double, height: Double, in visible: Rect) -> Rect {
        Rect(x: visible.maxX - width - margin, y: visible.y + margin, width: width, height: height)
    }

    /// The stored position (`overlay_position`, "1200,20": the bottom left corner), or nil.
    public static func parseOrigin(_ raw: String?) -> (x: Double, y: Double)? {
        guard let raw else { return nil }
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",")
        guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]),
              x.isFinite, y.isFinite else { return nil }
        return (x, y)
    }

    public static func originValue(x: Double, y: Double) -> String { "\(Int(x.rounded())),\(Int(y.rounded()))" }

    /// `frame` moved, never resized, so that it lies inside `visible`: after a display was
    /// unplugged or its resolution changed. One larger than the screen keeps its top left corner
    /// reachable, where the wave is.
    public static func kept(_ frame: Rect, in visible: Rect) -> Rect {
        var moved = frame
        moved.x = frame.width > visible.width ? visible.x
            : min(max(frame.x, visible.x), visible.maxX - frame.width)
        moved.y = frame.height > visible.height ? visible.maxY - frame.height
            : min(max(frame.y, visible.y), visible.maxY - frame.height)
        return moved
    }
}

/// The sign in front of the wave: what the app is doing, as a symbol, so that the state is not
/// told by colour alone.
public enum OverlayBadge: Equatable, CaseIterable {
    case idle, recording, transcribing, speaking, listening, loading, problem

    /// The recorder's state, as the overlay needs it.
    public enum Recorder: Equatable { case idle, recording, transcribing, listening }

    /// A recording comes first: it is what the user is doing right now. Then a status (a problem
    /// or the model loading), then a reply read aloud, then the recorder's own state.
    public static func current(recorder: Recorder, speaking: Bool, hasStatus: Bool,
                               statusIsError: Bool) -> OverlayBadge {
        if recorder == .recording { return .recording }
        if hasStatus { return statusIsError ? .problem : .loading }
        if speaking && recorder == .idle { return .speaking }
        switch recorder {
        case .recording: return .recording
        case .transcribing: return .transcribing
        case .listening: return .listening
        case .idle: return .idle
        }
    }

    /// An SF Symbol, all present since macOS 14.
    public var symbol: String {
        switch self {
        case .idle: return "circle.fill"
        case .recording: return "mic.fill"
        case .transcribing: return "ellipsis"
        case .speaking: return "speaker.wave.2.fill"
        case .listening: return "ear"
        case .loading: return "hourglass"
        case .problem: return "exclamationmark.triangle.fill"
        }
    }

    /// The word for the state: read by VoiceOver, shown as a tooltip, and beside the sign when
    /// the overlay is wide. Empty at rest; a status has its own sentence.
    public var word: String {
        switch self {
        case .idle, .loading, .problem: return ""
        case .recording: return "Recording"
        case .transcribing: return "Transcribing"
        case .speaking: return "Speaking"
        case .listening: return "Listening"
        }
    }
}
