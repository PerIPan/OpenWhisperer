import Foundation
import SwiftUI
import Combine
import OpenWhispererKit

/// The overlay's window: a panel that never takes the keyboard from the app in front. Through 2.1
/// it was a window that could become key, so a click on it (to copy a line, to move it) made Open
/// Whisperer the active app, and the next Cmd+V went nowhere until the terminal was clicked again.
private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Told of the left mouse button's events before the views get them: a drag that starts
    /// anywhere on the overlay moves it (`TranscriptionOverlay.leftMouse`).
    var onLeftMouse: ((NSEvent) -> Void)?
    /// The press ended inside AppKit (an edge was dragged to resize): no move is pending.
    var onPressEndedInside: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp: onLeftMouse?(event)
        default: break
        }
        super.sendEvent(event)
        if event.type == .leftMouseDown, NSEvent.pressedMouseButtons & 1 == 0 { onPressEndedInside?() }
    }
}

/// Hosting view that takes the first click although the app is not active, and leaves moving the
/// window to the overlay itself (`TranscriptionOverlay.leftMouse`).
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    /// The system went from light to dark or back (Auto Glass and Cream follow it).
    var onAppearanceChange: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?()
    }
}

/// The overlay's measures, from the visual spec of 26 Dec 2026 (2.2.0). The build Mac has no
/// display: they were checked in the pictures of `--render-overlay`, which carry no blur and no
/// motion. The ones marked "by eye" are the first to tune on a real display, in the direction
/// given. The glass's tint is in `OWGlass`, which the windows share.
enum OverlayMetrics {
    static let faceRadius: CGFloat = 16
    static let plateRadius: CGFloat = 8
    /// The overlay at rest: the badge and the wave, nothing else.
    static let rowHeight: CGFloat = 44
    static let waveHeight: CGFloat = 28
    static let badgeSize: CGFloat = 20
    /// From this width the badge has room for its word ("Recording").
    static let wideFrom: CGFloat = 280
    static let badgeSlotWide: CGFloat = 92
    static let edge: CGFloat = 8
    /// While the row says who speaks it keeps its height: 4 + wave 21 + 1 + line 14 + 4. The wave gives
    /// up a quarter of its own, the rest is the row's empty margin.
    static let namedEdge: CGFloat = 4
    static let nameGap: CGFloat = 1
    static let nameHeight: CGFloat = 14
    static let namedWaveHeight = rowHeight - namedEdge * 2 - nameGap - nameHeight
    /// The resize grip's hit area, at the top centre.
    static let gripWidth: CGFloat = 60
    static let gripHeight: CGFloat = 12
    /// A press that travels this far is a move of the overlay, not a click.
    static let moveThreshold: CGFloat = 3
    /// Text stops here when the window is dragged wider: longer lines are hard to read.
    static let textMeasure: CGFloat = 520
    /// By eye: the plate under text, and the casing around the wave's bars and the grip. Both
    /// live in the Kit, where `OWThemeChecks` holds what sits on them readable over a black and
    /// over a white backdrop in every theme.
    static let textPlate = OverlayFace.textPlateOpacity
    static let casing = OverlayFace.casingOpacity
    /// By eye: the dark plate LED Bars, Graph and Curtain keep on glass (their colours were made
    /// for a dark face; on plain glass they failed on 17 Jul 2026).
    static let analyzerPlate: Double = 0.90
}

class TranscriptionOverlay: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = TranscriptionOverlay()

    private var window: NSWindow?
    /// The themed face's tint layer, kept so a theme change can repaint it. `.cgColor` resolves a
    /// dynamic NSColor immediately, so it cannot update itself.
    private var tintView: NSView?
    private var effectView: NSVisualEffectView?
    /// The system's glass (`NSGlassEffectView`, macOS 26 and later). Held as a plain view: the
    /// class does not exist before 26.
    private var glassView: NSView?
    /// True while the window is replaced by one with another face: that close is not the user's.
    private var isRebuilding = false
    /// Counts the view trees made. A window that was closed can outlive its close for a moment,
    /// with views that still listen to the overlay and still report heights, measured at the old
    /// window's width: only the newest tree's are taken (`noteMeasured`).
    private var viewGeneration = 0
    /// The SwiftUI content of the window, for `stage`.
    private weak var contentHost: NSView?
    /// Set only by `stage` (`--render-overlay`): what a picture is drawn with, in place of the
    /// stored size, the system's display options and the screen. Nil in the running app.
    private var staging: Staging?

    override init() {
        super.init()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displayOptionsChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    // MARK: - Face

    /// The page colour the themed face takes, in the window's own appearance: Auto Glass has a
    /// light and a dark one. Cream keeps its historic smoked-dark instrument face in both.
    private static func faceplatePage(in appearance: NSAppearance) -> (color: NSColor, isLight: Bool) {
        let page = ThemeManager.shared.theme == .cream ? OWTheme.creamDarkPage : OWGlass.page(in: appearance)
        return (NSColor.ow(page, page), OWGlass.isLight(page))
    }

    /// The themed face's colour for the active theme.
    ///
    /// A light page needs to sit almost opaquely: `.hudWindow` is a dark material in both
    /// appearances, so at the original 0.75 the blur dominated and every light theme came out
    /// the same muddy grey rather than its own colour. With "Reduce transparency" it is solid.
    private static func faceplateColor(opaque: Bool, in appearance: NSAppearance) -> NSColor {
        let page = faceplatePage(in: appearance)
        return page.color.withAlphaComponent(opaque ? 1 : page.isLight ? 0.94 : 0.75)
    }

    /// Dark themes keep the HUD material; light ones would be dragged grey by it.
    private static func faceplateMaterial(in appearance: NSAppearance) -> NSVisualEffectView.Material {
        faceplatePage(in: appearance).isLight ? .windowBackground : .hudWindow
    }

    /// Repaint the overlay after the user picks a different theme.
    ///
    /// Two separate things need poking: the face holds resolved colours (a `CALayer` colour, the
    /// glass's tint), which nothing re-evaluates on its own, and the SwiftUI content above it
    /// only re-reads `OWColor` when something it observes changes — so publish as well, or the
    /// bars keep their old palette until the next redraw.
    func refreshTheme() {
        if let window { ThemeManager.style(window) }
        repaintFace()
        objectWillChange.send()
    }

    /// The face's colours are resolved once, in the window's appearance: set them again when
    /// the theme or that appearance changes.
    private func repaintFace() {
        guard let window else { return }
        let appearance = window.effectiveAppearance
        tintView?.layer?.backgroundColor = Self.faceplateColor(opaque: reducesTransparency, in: appearance).cgColor
        if drawnFace == .themed { effectView?.material = Self.faceplateMaterial(in: appearance) }
        if drawnFace == .glass, let glass = glassView ?? effectView { OWGlass.repaint(glass, in: appearance) }
    }

    /// The overlay is switched on (Settings → Dictation, or Show Overlay in the menu). Not the
    /// same as on screen: with "Show only while active" it is on, and out of sight at rest.
    @Published var isVisible: Bool = false
    /// The window is on screen. The spectrum gate follows this, not `isVisible`: nobody needs
    /// bands for a window that is not shown.
    @Published private(set) var isOnScreen = false {
        didSet { SpectrumGate.update(visible: isOnScreen, style: analyzerStyle) }
    }
    /// "Show only while active" (`overlay_active_only`, presence = on).
    @Published private(set) var activeOnly = FileManager.default.fileExists(atPath: Paths.overlayActiveOnly.path)
    /// The face chosen in Settings (`overlay_face`).
    @Published private(set) var face = OverlayFace.parse(try? String(contentsOf: Paths.overlayFace, encoding: .utf8))
    /// The face that is drawn: `face`, or themed while "Reduce transparency" is on.
    @Published private(set) var drawnFace: OverlayFace = .themed
    /// The system's own glass draws the face (macOS 26 and later). Before, a blur stands in and
    /// gets an edge, which the system's glass brings itself.
    @Published private(set) var hasSystemGlass = false
    @Published private(set) var reducesTransparency = false
    /// "Increase contrast": every plate is solid.
    @Published private(set) var increasesContrast = false
    /// Wide enough for the badge's word.
    @Published private(set) var isWide = false
    /// The pointer is over the overlay: the text just typed stays, and the grip shows.
    @Published var isHovered = false {
        didSet { if oldValue != isHovered { hoverChanged() } }
    }

    var onGlass: Bool { drawnFace == .glass }
    /// A plate's opacity: as given, or solid with "Increase contrast".
    func plate(_ opacity: Double) -> Double { increasesContrast ? 1 : opacity }

    /// Mirrors `TTSPlaybackState.shared.isPlaying`, subscribed once in `show()`. Was a
    /// 0.3 s `tts_playing.lock` poll until 2026-09-06 — the writer is in this process.
    @Published var isTTSPlaying: Bool = false
    private var ttsStateCancellable: AnyCancellable?
    private var callerNameCancellable: AnyCancellable?
    /// Who speaks: the name that came with the text whose turn it is, cleaned (`SpeakerName`). Mirrors
    /// `TTSPlaybackState.shared.callerName`. Whether it shows is for `OverlaySpeaker` to say.
    @Published private(set) var callerName: String?

    /// The current PTT key label shown in the overlay (e.g. "Ctrl", "fn").
    @Published var pttKeyLabel: String = "Ctrl"

    /// Active analyzer style (wave / LED bars / graph / curtain). Read from the pref
    /// file on show(); Settings writes the file and updates this directly.
    @Published var analyzerStyle: OverlayStyle = .defaultStyle {
        didSet {
            SpectrumGate.update(visible: isOnScreen, style: analyzerStyle)
            guard oldValue != analyzerStyle, window != nil else { return }
            setHeightLimits(nil)
            forgetMeasures()   // another layout: its views report their own
            if analyzerStyle == .wave { applyHeight(animated: false) } else { restoreSavedHeight() }
        }
    }

    /// Current interaction mode — determines hint text during recording.
    @Published var interactionMode: InteractionMode = .holdToTalk

    /// Reference to dictation manager for waveform display.
    ///
    /// The new recorder reference is published through `currentRecorder`, so the live SwiftUI
    /// tree picks it up; the hosting view is never rebuilt for it.
    var dictationManager: DictationManager? {
        didSet {
            if let dm = dictationManager {
                currentRecorder = dm.recorder
            }
            wireStatus()
        }
    }

    /// Mirrors the speech model's status into the overlay so it shows "Loading speech model…"
    /// or why the load failed.
    @Published var statusText: String?
    @Published var statusIsError: Bool = false

    private var statusCancellables = Set<AnyCancellable>()

    /// The live recorder reference. Published so the SwiftUI view tree reacts to recorder swaps
    /// without a new hosting view: `@ObservedObject` inside `NSHostingView` works only if it
    /// holds the instance that is actually recording, and `show()` could once capture a
    /// throwaway `AudioRecorder()` that was then observed forever.
    @Published var currentRecorder: AudioRecorder = AudioRecorder(skipPermissionCheck: true)
    /// The recorder's state, mirrored: the badge and the rows read it here, so only the wave
    /// itself is redrawn with every level the recorder publishes.
    @Published private(set) var recorderState: AudioRecorder.State = .idle

    // MARK: - Dictated text (Wave style)

    struct Line: Identifiable {
        let id: Int
        let text: String
    }
    /// The last dictations, oldest first. Never more than the overlay can show.
    @Published private(set) var lines: [Line] = []
    private var nextLineId = 0
    /// The dictation just typed, while it stays to be read (`OverlayPresence.linger`). It shows
    /// even with no pinned row, then goes; the pointer over the overlay holds it.
    @Published private(set) var freshLineId: Int?
    private var freshWork: DispatchWorkItem?
    private var freshRanOutUnderPointer = false
    /// The fresh text's time is over. It is taken away once the overlay has faded out, when
    /// that is what follows ("Show only while active"): text that vanished and a window that
    /// shrank during the fade read as a glitch.
    private var freshExpired = false

    /// How many of the last dictations stay in view (0…3). Set by the resize grip; stored.
    @Published var transcriptLines: Int = TranscriptionOverlay.loadTranscriptLines()

    /// The dictations shown, newest first.
    var shownLines: [Line] {
        let count = OverlayText.rows(pinned: transcriptLines, available: lines.count,
                                     newestIsFresh: freshLineId != nil)
        return Array(lines.reversed().prefix(count))
    }

    /// The one place `overlay_lines` is read (`HookTests` holds it to one read and one write: a
    /// "legacy cleanup" once deleted the grip's value at every launch). With no file, the
    /// default: no kept rows.
    private static func loadTranscriptLines() -> Int {
        let raw = (try? String(contentsOf: Paths.overlayLines, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let stored = Int(raw ?? "") else { return OverlayText.defaultPinned }
        return OverlayText.clampPinned(stored)
    }
    private static func store(lines: Int) {
        try? String(lines).write(to: Paths.overlayLines, atomically: true, encoding: .utf8)
    }
    func persistTranscriptLines() { Self.store(lines: transcriptLines) }

    /// How many dictations stay in view, from Settings → Dictation (the grip sets the same).
    func setPinned(_ count: Int) {
        let next = OverlayText.clampPinned(count)
        guard next != transcriptLines else { return }
        transcriptLines = next
        persistTranscriptLines()
    }

    private func add(_ text: String) {
        nextLineId += 1
        lines.append(Line(id: nextLineId, text: text))
        if lines.count > OverlayText.maxPinned { lines.removeFirst(lines.count - OverlayText.maxPinned) }
        freshLineId = nextLineId
        freshRanOutUnderPointer = false
        freshExpired = false
        armFresh(after: OverlayPresence.linger(characters: text.count))
        updatePresence()
    }

    /// "Clear" in Recent Dictations empties the overlay too.
    func clearLines() {
        freshWork?.cancel()
        freshWork = nil
        freshRanOutUnderPointer = false
        freshExpired = false
        lines = []
        freshLineId = nil
        updatePresence()
    }

    private func armFresh(after seconds: TimeInterval) {
        freshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.freshRanOut() }
        freshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func freshRanOut() {
        freshWork = nil
        // Being read or copied: it goes a moment after the pointer has left. The pointer is
        // asked itself: a window that went away under it reports no leaving, and "hovered"
        // would then hold the text, and the overlay, for good.
        if isHovered, pointerIsOver { freshRanOutUnderPointer = true; return }
        freshRanOutUnderPointer = false
        if isHovered { isHovered = false }
        guard freshLineId != nil else { return }
        freshExpired = true
        updatePresence()   // takes the text away: now, or after the fade
    }

    private var pointerIsOver: Bool {
        guard let w = window, w.isVisible else { return false }
        return w.frame.contains(NSEvent.mouseLocation)
    }

    private func dropExpiredFresh() {
        guard freshExpired else { return }
        freshExpired = false
        if freshLineId != nil { freshLineId = nil }
    }

    private func hoverChanged() {
        if !isHovered, freshRanOutUnderPointer { armFresh(after: OverlayPresence.lingerAfterHover) }
        updatePresence()   // under the pointer it stays ("Show only while active")
    }

    /// The screen the window is on. `NSWindow.screen` is nil while the window is ordered out
    /// ("Show only while active"): the screen is then found by the window's frame, or the
    /// overlay of a second display would be judged, and moved, by the main one.
    private func screen(of w: NSWindow) -> NSScreen? {
        w.screen ?? NSScreen.screens.first { $0.frame.intersects(w.frame) } ?? NSScreen.main
    }

    // MARK: - Size and place

    /// Heights the views report: the row with the badge and the wave (or a message in full),
    /// and the dictated text at the window's width.
    private var measuredTop: CGFloat = OverlayMetrics.rowHeight
    private var measuredText: CGFloat = 0
    /// The height an animation of the window is on its way to. The window's own frame is
    /// somewhere in between until it ends, so the next fit compares against this.
    private var heightInFlight: CGFloat?
    /// The room the text gets: all of it, until the overlay would pass half the screen.
    @Published private(set) var textAreaHeight: CGFloat = 0
    @Published private(set) var textScrolls = false
    /// True while the grip is dragged: the window follows the pointer without animation.
    var isGripDragging = false
    /// The top edge is the one that stays put (`OverlayPlacement.growsDown`). Settled where the
    /// overlay is placed or left, not at every fit: the frame of a grown overlay would answer
    /// differently, and the overlay would creep.
    private var growsDown = false
    /// Where a press began: the pointer, the window's left edge, and the edge that stays put
    /// (`growsDown`). Not its origin: under the menu bar the bottom edge moves when text arrives
    /// or leaves during the drag, and the overlay would jump by that height.
    private var moveStart: (mouse: NSPoint, x: CGFloat, anchorY: CGFloat)?
    private var isMoving = false
    /// The press now down, or the last one, moved the overlay: its release is not a click on a row.
    private(set) var pressMoved = false

    /// Before a new set of views reports: a height nothing shows any more is never kept (a view
    /// that measures zero from the start reports nothing).
    private func forgetMeasures() {
        measuredTop = OverlayMetrics.rowHeight
        measuredText = 0
        heightInFlight = nil
        if textAreaHeight != 0 { textAreaHeight = 0 }
        if textScrolls { textScrolls = false }
    }

    func noteMeasured(top: CGFloat, from generation: Int) {
        guard generation == viewGeneration, abs(top - measuredTop) > 0.5 else { return }
        measuredTop = top
        applyHeight()
    }

    func noteMeasured(text: CGFloat, from generation: Int) {
        guard generation == viewGeneration, abs(text - measuredText) > 0.5 else { return }
        measuredText = text
        applyHeight()
    }

    /// Fit the Wave window to its content: one edge stays, the other moves (`growsDown`). Never
    /// while the user drags an edge (that would fight the drag); it is applied when the drag
    /// ends. The frame is animated through the animator, which does not hold the main thread:
    /// the text arrives while the app is typing it. No-op for the other styles, which keep a
    /// free height.
    func applyHeight(animated: Bool = true) {
        guard let w = window, analyzerStyle == .wave, !w.inLiveResize else { return }
        let top = max(measuredTop, OverlayMetrics.rowHeight)
        let chrome = top + OverlayMetrics.edge
        let visible = staging?.screen ?? screen(of: w)?.visibleFrame ?? .zero
        let room = growsDown ? w.frame.maxY - visible.minY : visible.maxY - w.frame.minY
        let area = OverlayText.area(measured: Double(measuredText), chrome: Double(chrome),
                                    screenHeight: Double(visible.height), room: Double(room))
        if abs(textAreaHeight - CGFloat(area.height)) > 0.5 { textAreaHeight = CGFloat(area.height) }
        if textScrolls != area.scrolls { textScrolls = area.scrolls }
        var frame = w.frame
        let height = area.height > 0 ? chrome + CGFloat(area.height) : top
        // Out of sight (ordered out, or about to fade in): it takes its size at once.
        let still = !animated || isGripDragging || isMoving || !w.isVisible || w.alphaValue == 0
            || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Nothing to do when it has that height, or is on its way to it. One that is on its way
        // and must now stand still is ended below.
        let inFlight = heightInFlight
        // Also when there is nothing to fit: a window made again starts with the limits of the
        // resting height, and is then given the frame it had.
        setHeightLimits(height)
        if abs((inFlight ?? frame.height) - height) <= 0.5, !(still && inFlight != nil) { return }
        if growsDown { frame.origin.y = frame.maxY - height }
        frame.size.height = height
        heightInFlight = still ? nil : height
        NSAnimationContext.runAnimationGroup({ context in
            // Through the animator in both cases: a plain setFrame would not end an animation
            // that is under way, which would then carry the window to its old target.
            context.duration = still ? 0 : 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            w.animator().setFrame(frame, display: true)
        }, completionHandler: { [weak self] in
            if self?.heightInFlight == height { self?.heightInFlight = nil }
        })
    }

    /// The height the user gave LED Bars, Graph and Curtain (used when leaving the Wave style).
    private func restoreSavedHeight() {
        guard let w = window else { return }
        setHeightLimits(nil)
        var frame = w.frame
        let height = CGFloat(Self.storedSize().height)
        // Under the menu bar the top edge stays, as it does for Wave.
        if growsDown { frame.origin.y = frame.maxY - height }
        frame.size.height = height
        heightInFlight = nil
        // Through the animator: a plain setFrame would not end a fit that is under way.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            w.animator().setFrame(frame, display: true)
        }
    }

    /// Wave is as tall as its content, so only its width is the user's to drag: with the two
    /// limits equal, AppKit offers no resize at the top and bottom edges. Left free, a press
    /// near those edges stretched the window (put back on release) where the user meant to
    /// move it, and the grip sits on the top edge. The other styles keep a free height.
    private func setHeightLimits(_ waveHeight: CGFloat?) {
        guard let w = window else { return }
        if analyzerStyle == .wave, let waveHeight {
            w.contentMinSize = NSSize(width: OverlaySize.minWidth, height: waveHeight)
            w.contentMaxSize = NSSize(width: OverlaySize.maxWidth, height: waveHeight)
        } else {
            w.contentMinSize = NSSize(width: OverlaySize.minWidth, height: OverlaySize.minHeight)
            w.contentMaxSize = NSSize(width: OverlaySize.maxWidth, height: OverlaySize.maxHeight)
        }
    }

    /// The backstop for the same: a drag of an edge never changes Wave's height.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard analyzerStyle == .wave, sender.inLiveResize else { return frameSize }
        return NSSize(width: frameSize.width, height: sender.frame.height)
    }

    /// Which edge stays put, from where the overlay now is.
    private func settleAnchor() {
        guard let w = window, let visible = screen(of: w)?.visibleFrame else { return }
        growsDown = OverlayPlacement.growsDown(Self.rect(w.frame), in: Self.rect(visible))
    }

    /// The place is stored as the resting overlay's: stored while grown for text, an overlay
    /// that grows downward would come back lower by the text's height.
    private func storePosition() {
        guard let w = window else { return }
        let rest = analyzerStyle == .wave ? OverlayMetrics.rowHeight : w.frame.height
        let y = growsDown ? w.frame.maxY - rest : w.frame.minY
        try? OverlayPlacement.originValue(x: Double(w.frame.minX), y: Double(y))
            .write(to: Paths.overlayPosition, atomically: true, encoding: .utf8)
    }

    /// The size the user gave the overlay; with no file, the default: the smallest.
    private static func storedSize() -> OverlaySize {
        OverlaySize.parse(try? String(contentsOf: Paths.overlaySize, encoding: .utf8))
    }
    private static func store(_ size: OverlaySize) {
        try? size.fileValue.write(to: Paths.overlaySize, atomically: true, encoding: .utf8)
    }

    private static func rect(_ r: NSRect) -> OverlayPlacement.Rect {
        .init(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
    }

    private static func kept(_ frame: NSRect, in visible: NSRect) -> NSRect {
        let moved = OverlayPlacement.kept(rect(frame), in: rect(visible))
        return NSRect(x: moved.x, y: moved.y, width: frame.width, height: frame.height)
    }

    /// Where the user left it (`overlay_position`), if a screen still shows that spot; else the
    /// bottom right corner of the main screen.
    private func place(_ w: NSWindow) {
        let size = w.frame.size
        if let origin = OverlayPlacement.parseOrigin(try? String(contentsOf: Paths.overlayPosition, encoding: .utf8)) {
            let frame = NSRect(origin: NSPoint(x: origin.x, y: origin.y), size: size)
            if let screen = NSScreen.screens.first(where: { $0.frame.intersects(frame) }) {
                w.setFrameOrigin(Self.kept(frame, in: screen.visibleFrame).origin)
                return
            }
        }
        if let visible = NSScreen.main?.visibleFrame {
            let spot = OverlayPlacement.bottomRight(width: Double(size.width), height: Double(size.height),
                                                    in: Self.rect(visible))
            w.setFrameOrigin(NSPoint(x: spot.x, y: spot.y))
        }
    }

    /// `place`, then which edge stays put there.
    private func placeAndSettle(_ w: NSWindow) {
        place(w)
        if let visible = screen(of: w)?.visibleFrame {
            growsDown = OverlayPlacement.growsDown(Self.rect(w.frame), in: Self.rect(visible))
        }
    }

    /// A display was unplugged or changed its resolution: bring the overlay back into view.
    @objc private func screensChanged() {
        guard let w = window, let visible = screen(of: w)?.visibleFrame else { return }
        let moved = Self.kept(w.frame, in: visible)
        if moved.origin != w.frame.origin { w.setFrameOrigin(moved.origin) }
        settleAnchor()
        applyHeight(animated: false)
    }

    // MARK: - Moving it

    /// A press anywhere on the overlay that travels `moveThreshold` moves it, read from the
    /// panel's own events and in screen coordinates. Through 2.1 AppKit moved the window by its
    /// background, and the resize grip switched that off while the pointer was over it: when the
    /// pointer left the overlay through the grip, which went away with it, nothing switched it
    /// back on, and the overlay could no longer be moved. Here every press starts clean.
    fileprivate func leftMouse(_ event: NSEvent) {
        guard let w = window else { return }
        switch event.type {
        case .leftMouseDown:
            pressMoved = false
            isMoving = false
            let overGrip = isOverGrip(event.locationInWindow, in: w)
            // A grip drag that was cancelled never reported its end: a new press starts clean,
            // or no drag would move the overlay again.
            if !overGrip { isGripDragging = false }
            moveStart = overGrip ? nil : (NSEvent.mouseLocation, w.frame.minX, growsDown ? w.frame.maxY : w.frame.minY)
        case .leftMouseDragged:
            guard let start = moveStart, !isGripDragging, !w.inLiveResize else { return }
            let mouse = NSEvent.mouseLocation
            let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
            if !isMoving {
                guard dx * dx + dy * dy >= OverlayMetrics.moveThreshold * OverlayMetrics.moveThreshold else { return }
                isMoving = true
                pressMoved = true
                // A growth under way would pull the window back to where it started.
                if heightInFlight != nil { applyHeight(animated: false) }
            }
            let y = growsDown ? start.anchorY + dy - w.frame.height : start.anchorY + dy
            w.setFrameOrigin(NSPoint(x: start.x + dx, y: y))
        case .leftMouseUp:
            let moved = isMoving
            cancelMove()
            if moved {
                finishMove()
                // The row under the release has seen `pressMoved` by the next turn of the run
                // loop. Left set, a later press by VoiceOver, which sends no mouse down, would
                // copy nothing.
                DispatchQueue.main.async { [weak self] in self?.pressMoved = false }
            }
        default:
            break
        }
    }

    fileprivate func cancelMove() {
        moveStart = nil
        isMoving = false
    }

    /// The grip, at the top centre of the Wave overlay, has the drag for itself.
    private func isOverGrip(_ point: NSPoint, in w: NSWindow) -> Bool {
        analyzerStyle == .wave
            && abs(point.x - w.frame.width / 2) <= OverlayMetrics.gripWidth / 2
            && point.y >= w.frame.height - OverlayMetrics.gripHeight
    }

    private func finishMove() {
        guard let w = window else { return }
        // Never left where it cannot be reached again.
        if let visible = screen(of: w)?.visibleFrame {
            let moved = Self.kept(w.frame, in: visible)
            if moved.origin != w.frame.origin { w.setFrameOrigin(moved.origin) }
        }
        settleAnchor()
        storePosition()
        applyHeight()   // the room it can grow into has changed
        updatePresence()   // out of the user's hand
    }

    // MARK: - On and off

    func show() {
        try? FileManager.default.removeItem(at: Paths.overlayHidden)
        analyzerStyle = OverlayStyle.parse(try? String(contentsOf: Paths.overlayStyle, encoding: .utf8))
        if let dm = dictationManager {
            currentRecorder = dm.recorder
        }
        if window == nil { buildWindow() }
        isVisible = true
        mirrorTTSPlaybackState()
        // Out of sight at rest, it still shows itself when it is switched on.
        if activeOnly { startGrace(OverlayPresence.graceAfterSwitchedOn) }
        updatePresence()
    }

    func hide() {
        try? "on".write(to: Paths.overlayHidden, atomically: true, encoding: .utf8)
        window?.close()
        letGo()
    }

    func windowWillClose(_ notification: Notification) {
        guard !isRebuilding else { return }
        letGo()
    }

    /// The window is gone: nothing of it is kept, and nothing is pending for it.
    private func letGo() {
        appearWork?.cancel()
        appearWork = nil
        graceWork?.cancel()
        graceWork = nil
        inGrace = false
        cancelMove()
        isGripDragging = false
        // The face holds the whole view tree, which listens to the recorder: let it go, now and
        // not when the closed window is freed.
        window?.contentView = nil
        effectView = nil
        tintView = nil
        glassView = nil
        window = nil
        isVisible = false
        if isOnScreen { isOnScreen = false }
        if isHovered { isHovered = false }   // a window that goes away reports no leaving
    }

    /// "Show only while active" (Settings → Dictation).
    func setActiveOnly(_ on: Bool) {
        guard on != activeOnly else { return }
        activeOnly = on
        if on {
            try? "on".write(to: Paths.overlayActiveOnly, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: Paths.overlayActiveOnly)
        }
        updatePresence()
    }

    /// Glass or themed (Settings → Dictation). The window is made again with the other face.
    func setFace(_ new: OverlayFace) {
        guard new != face else { return }
        face = new
        try? new.rawValue.write(to: Paths.overlayFace, atomically: true, encoding: .utf8)
        rebuildWindow()
    }

    @objc private func displayOptionsChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let workspace = NSWorkspace.shared
            if self.increasesContrast != workspace.accessibilityDisplayShouldIncreaseContrast {
                self.increasesContrast = workspace.accessibilityDisplayShouldIncreaseContrast
            }
            if self.window != nil, self.reducesTransparency != workspace.accessibilityDisplayShouldReduceTransparency {
                self.rebuildWindow()
            }
        }
    }

    private func buildWindow() {
        // The view reads the overlay as its single source of truth, the recorder included
        // (`currentRecorder`), so a recorder swap never needs a new hosting view.
        forgetMeasures()
        viewGeneration += 1
        let hostingView = FirstMouseHostingView(rootView: OverlayView(overlay: self, generation: viewGeneration))
        contentHost = hostingView
        hostingView.onAppearanceChange = { [weak self] in self?.repaintFace() }
        // The window's size is ours (stored, fitted to the content, dragged by the user): the
        // root view has no fixed frame, so intrinsic-size constraints must not fight it.
        hostingView.sizingOptions = []

        let size = staging?.size ?? Self.storedSize()
        // Wave is made at its resting height: placed at the stored one and then fitted, an
        // overlay parked near the top came back lower by the difference.
        let height = analyzerStyle == .wave ? OverlayMetrics.rowHeight : CGFloat(size.height)
        let w = OverlayPanel(
            contentRect: NSRect(x: 0, y: 0, width: size.width, height: height),
            // .nonactivatingPanel: a click never makes Open Whisperer the active app.
            // .resizable: invisible edge grips, no chrome.
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        w.isFloatingPanel = true
        w.hidesOnDeactivate = false          // a panel's default would hide it: the app is never active
        w.becomesKeyOnlyIfNeeded = true
        w.allowsToolTipsWhenApplicationIsInactive = true
        // Hiding the app (Cmd+H in Settings) would take the overlay with it, and nothing brings
        // it back: the app is never made active again by a dictation.
        w.canHide = false
        // Set, even to false, this ends the system's own rule for a see-through window, which
        // lets a click on a fully transparent point through to the app behind. Whether bare
        // glass counts as transparent there is not known; a press on it must move the overlay.
        w.ignoresMouseEvents = false
        w.level = .floating
        // On every Space and over full-screen apps: dictation goes on there too.
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.isReleasedWhenClosed = false
        w.isMovableByWindowBackground = false   // moved by `leftMouse`, see there
        w.onLeftMouse = { [weak self] event in self?.leftMouse(event) }
        w.onPressEndedInside = { [weak self] in self?.cancelMove() }
        w.delegate = self
        w.backgroundColor = .clear
        w.isOpaque = false
        // No system shadow: on a see-through window it is drawn again as the content changes,
        // and on the dark themed face its light rim read as a border.
        w.hasShadow = false
        ThemeManager.style(w)   // before the face: its colours are resolved in the window's appearance

        let workspace = NSWorkspace.shared
        reducesTransparency = staging?.reducesTransparency ?? workspace.accessibilityDisplayShouldReduceTransparency
        increasesContrast = staging?.increasesContrast ?? workspace.accessibilityDisplayShouldIncreaseContrast
        w.contentView = makeFace(holding: hostingView, in: w.effectiveAppearance)
        isWide = w.frame.width >= OverlayMetrics.wideFrom

        if staging == nil { placeAndSettle(w) } else { growsDown = false }
        w.alphaValue = 0   // `updatePresence` brings it on screen
        self.window = w
        setHeightLimits(analyzerStyle == .wave ? height : nil)
        if analyzerStyle == .wave { applyHeight(animated: false) }
    }

    /// The window's content view: the face with the SwiftUI content on it.
    private func makeFace(holding content: NSView, in appearance: NSAppearance) -> NSView {
        let shown = face.shown(reduceTransparency: reducesTransparency)
        drawnFace = shown
        tintView = nil
        effectView = nil
        glassView = nil
        hasSystemGlass = false

        // A picture can ask for the face of macOS 14 and 15, so that it is built on a newer Mac.
        if shown == .glass, staging?.beforeSystemGlass != true,
           let glass = OWGlass.system(holding: content, cornerRadius: OverlayMetrics.faceRadius, in: appearance) {
            glassView = glass
            hasSystemGlass = true
            return glass
        }

        let effect: NSVisualEffectView
        if shown == .glass {
            effect = OWGlass.blur(OWGlass.standInMaterial(in: appearance), holding: [content])
        } else {
            let tint = NSView()
            tint.wantsLayer = true
            tint.layer?.backgroundColor = Self.faceplateColor(opaque: reducesTransparency, in: appearance).cgColor
            tintView = tint
            effect = OWGlass.blur(Self.faceplateMaterial(in: appearance), holding: [tint, content])
        }
        effect.maskImage = Self.faceplateMask()
        effectView = effect
        return effect
    }

    /// Replace the window by one with the face that is now due, in the same place.
    private func rebuildWindow() {
        guard let old = window else { return }
        let frame = old.frame
        let wasOnScreen = isOnScreen
        isRebuilding = true
        old.close()
        isRebuilding = false
        old.contentView = nil   // its views stop listening now
        window = nil
        buildWindow()
        guard let w = window else { return }
        w.setFrame(frame, display: false)
        settleAnchor()
        // The new views report their heights before the window is shown: fitted to none, it
        // would drop to the wave alone and grow back.
        w.contentView?.layoutSubtreeIfNeeded()
        if analyzerStyle == .wave { applyHeight(animated: false) }
        if wasOnScreen {
            w.alphaValue = 1
            w.orderFrontRegardless()
        }
    }

    func windowDidResize(_ notification: Notification) {
        guard let w = window else { return }
        let wide = w.frame.width >= OverlayMetrics.wideFrom
        if wide != isWide { isWide = wide }
    }

    /// Store the user's drag-resize (borderless window: frame == content size). Wave takes the
    /// width only: its height always fits its content, and is put back when the drag ends.
    func windowDidEndLiveResize(_ notification: Notification) {
        guard let w = notification.object as? NSWindow else { return }
        let height = analyzerStyle == .wave ? Self.storedSize().height : Double(w.frame.height)
        Self.store(OverlaySize(width: Double(w.frame.width), height: height))
        // A drag of an edge moved the overlay too: of the left one its origin, of the right
        // one its distance from the screen's edge, which is where it is put with no place stored.
        storePosition()
        // On the next turn of the run loop: the resize may still count as under way here, and
        // the fit refuses to run during one.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.analyzerStyle == .wave { self.applyHeight(animated: false) }
            self.updatePresence()   // out of the user's hand
        }
    }

    /// Stretchable rounded-rect mask for the effect view — the sanctioned way to shape
    /// an NSVisualEffectView (touching its layer breaks the blur). Cap insets on
    /// all four edges so the corners stay crisp at any size.
    private static func faceplateMask() -> NSImage {
        let radius = OverlayMetrics.faceRadius
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    // MARK: - On screen

    private var appearWork: DispatchWorkItem?
    private var graceWork: DispatchWorkItem?
    private var inGrace = false
    private var lastActivity = (recording: false, transcribing: false, speaking: false)

    /// Bring the overlay on screen or take it off, as `OverlayPresence` says. Called at every
    /// change of what that reads: the recorder's state, a reply starting or ending, a message,
    /// the text just typed, the two settings.
    func updatePresence(recordingMayAppearNow: Bool = false) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard window != nil else { return }
        let now = (recording: recorderState == .recording, transcribing: recorderState == .uploading,
                   speaking: isTTSPlaying)
        if activeOnly {
            // Not gone the instant something ends: a moment to see that it did.
            if lastActivity.speaking, !now.speaking { startGrace(OverlayPresence.graceAfterReply) }
            if lastActivity.transcribing, !now.transcribing, !now.recording {
                startGrace(OverlayPresence.graceAfterTranscribing)
            }
        }
        lastActivity = now
        // In the user's hand, or under the pointer: it must not go away during a drag, which
        // the time it shows itself for after it is switched on is there for.
        let inHand = isMoving || isGripDragging || window?.inLiveResize == true || (isHovered && pointerIsOver)
        // Only Wave draws the text: the other styles would stay as an empty plate for it.
        let held = (analyzerStyle == .wave && freshLineId != nil && !freshExpired) || inGrace || inHand
        let wanted = OverlayPresence.isOnScreen(.init(
            enabled: isVisible, activeOnly: activeOnly, recording: now.recording,
            transcribing: now.transcribing, speaking: now.speaking, problem: statusIsError, freshText: held))
        guard wanted else {
            appearWork?.cancel()
            appearWork = nil
            setOnScreen(false)   // text whose time is over goes once the fade has ended
            if window?.isVisible != true { dropExpiredFresh() }
            return
        }
        dropExpiredFresh()   // it stays on screen: the text goes now
        // A recording alone waits a moment before it shows the overlay: with Ctrl as the key,
        // every Ctrl+C starts a recording and cancels it, and would flash the overlay.
        let recordingAlone = activeOnly && now.recording && !now.transcribing && !now.speaking
            && !statusIsError && !held
        if recordingAlone, !isOnScreen, !recordingMayAppearNow {
            guard appearWork == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                self?.appearWork = nil
                self?.updatePresence(recordingMayAppearNow: true)
            }
            appearWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + OverlayPresence.appearDelayForRecording, execute: work)
            return
        }
        appearWork?.cancel()
        appearWork = nil
        setOnScreen(true)
    }

    private func startGrace(_ seconds: TimeInterval) {
        graceWork?.cancel()
        inGrace = true
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.graceWork = nil
            self.inGrace = false
            self.updatePresence()
        }
        graceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Fade in or out; nothing moves. Out ends with the window ordered out, unless it was asked
    /// back in the meantime, which continues from the opacity it has.
    private func setOnScreen(_ on: Bool) {
        guard let w = window else { return }
        if on {
            guard !isOnScreen else { return }
            isOnScreen = true
            if !w.isVisible {
                w.alphaValue = 0
                w.orderFrontRegardless()   // the app is not active: plain orderFront may do nothing
                // Laid out before it fades in, so what the views measure sizes the window while
                // it is still out of sight.
                w.contentView?.layoutSubtreeIfNeeded()
                if analyzerStyle == .wave { applyHeight(animated: false) }
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.08   // short: a recording alone has waited already
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                w.animator().alphaValue = 1
            }
        } else {
            guard isOnScreen || w.isVisible else { return }
            if isOnScreen { isOnScreen = false }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                w.animator().alphaValue = 0
            }, completionHandler: { [weak self, weak w] in
                guard let self, let w, !self.isOnScreen, self.window === w else { return }
                w.orderOut(nil)
                // A window ordered out under the pointer reports no leaving.
                if self.isHovered { self.isHovered = false }
                self.dropExpiredFresh()
            })
        }
    }

    /// Mirror the in-process playback state. Set up once and kept for the app's lifetime:
    /// an idle Combine subscription costs nothing, where the timer it replaced woke the
    /// main thread 3.3x/second from launch for the life of the process.
    private func mirrorTTSPlaybackState() {
        guard ttsStateCancellable == nil else { return }
        // The name first: it is there when "Speaking" brings the overlay on screen.
        callerNameCancellable = TTSPlaybackState.shared.$callerName
            .receive(on: DispatchQueue.main)
            .sink { [weak self] name in
                guard let self, self.callerName != name else { return }
                self.callerName = name
            }
        ttsStateCancellable = TTSPlaybackState.shared.$isPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playing in
                guard let self, self.isTTSPlaying != playing else { return }
                self.isTTSPlaying = playing
                self.updatePresence()
            }
    }

    // MARK: - Status mirroring

    /// Subscribe to the managers' published state so the overlay stays in step with it.
    private func wireStatus() {
        statusCancellables.removeAll()
        // Recompute on the next main-loop tick so the @Published value has settled
        // (sinks fire on willSet, i.e. before the new value is stored).
        let recompute: () -> Void = { [weak self] in
            DispatchQueue.main.async { self?.recomputeStatus() }
        }
        if let dm = dictationManager {
            dm.$sttModelReady.sink { _ in recompute() }.store(in: &statusCancellables)
            dm.$sttFailed.sink { _ in recompute() }.store(in: &statusCancellables)
            dm.$sttStatus.sink { _ in recompute() }.store(in: &statusCancellables)
            dm.$handsFreeBlock.sink { _ in recompute() }.store(in: &statusCancellables)
            dm.$deliveryRefusal.sink { _ in recompute() }.store(in: &statusCancellables)
            // A recording, a transcription: what "Show only while active" shows the overlay for.
            // The value delivered is not used, the recorder is read at that moment: a cancelled
            // or empty recording goes through "transcribing" and back to rest in one call, and
            // the two values, arriving in turn, showed the overlay for over a second on every
            // Ctrl+C with Ctrl as the key.
            dm.recorder.$state
                .receive(on: DispatchQueue.main)
                .sink { [weak self, weak recorder = dm.recorder] _ in
                    guard let self, let state = recorder?.state, self.recorderState != state else { return }
                    self.recorderState = state
                    self.updatePresence()
                }
                .store(in: &statusCancellables)
            // The text of each dictation, for the rows under the wave.
            dm.$lastTranscription
                .dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] text in
                    guard let self, !text.isEmpty else { return }
                    self.add(text)
                }
                .store(in: &statusCancellables)
        }
        recomputeStatus()
    }

    /// Priority: STT failure (dictation-blocking) > hands-free off (no on-device speech
    /// model) > last dictation not typed (App Focus app not open) > STT still loading > ready.
    private func recomputeStatus() {
        var text: String?
        var isError = false
        if let dm = dictationManager {
            if dm.sttFailed {
                text = dm.sttStatus ?? "Speech model failed to load."
                isError = true
            } else if let block = dm.handsFreeBlock {
                text = block.overlayText
                isError = true
            } else if let refusal = dm.deliveryRefusal {
                text = refusal
                isError = true
            } else if !dm.sttModelReady {
                text = dm.sttStatus ?? "Loading speech model…"
            }
        }
        if statusText != text { statusText = text }
        if statusIsError != isError { statusIsError = isError }
        updatePresence()
    }
}

// MARK: - Pictures without a screen (`--render-overlay`)

extension TranscriptionOverlay {
    /// FOR THE OWNER'S CHOICE (asked 28 Dec 2026), REMOVE THE LAYOUT NOT CHOSEN. Who speaks has a line
    /// of its own under the full wave, and the overlay grows by it while a name shows. Without: the name
    /// is in the row, the wave a quarter lower, the overlay keeps its size. A picture alone can ask for
    /// it (`Scene.nameUnderWave`): in the running app nothing is staged.
    var nameUnderWave: Bool { staging?.nameUnderWave ?? false }

    /// The moment the speaking wave is drawn at in a picture, so that two pictures of it show the same
    /// wave; nil in the running app, where nothing is staged and it moves.
    var stillMoment: Double? { staging?.moment }

    /// One state of the overlay to draw, see `OverlaySnapshotMode`.
    struct Scene {
        var name: String
        var face: OverlayFace = .glass
        var style: OverlayStyle = .wave
        var width: Double = OverlaySize.minWidth
        /// LED Bars, Graph and Curtain keep the height they are given; Wave fits its content.
        var height: Double = OverlaySize.minHeight
        var recorder: AudioRecorder.State = .idle
        var speaking = false
        /// Who speaks, as a program sends it.
        var from: String?
        /// FOR THE OWNER'S CHOICE (asked 28 Dec 2026), see `TranscriptionOverlay.nameUnderWave`.
        var nameUnderWave = false
        var mode: InteractionMode = .holdToTalk
        var message: String?
        var messageIsError = false
        /// Dictations, oldest first.
        var texts: [String] = []
        var pinned = 0
        var newestIsFresh = false
        /// Microphone levels for the wave, 0…1.
        var levels: [Float] = []
        var reducesTransparency = false
        var increasesContrast = false
        var hovered = false
        /// Where the speaking wave stands (`stillMoment`). An average wave whose crest, at the smallest
        /// width, is as high as it gets: that is where a lower wave shows.
        var moment = 11.25
        /// The glass face as macOS 14 and 15 get it: a blur and an edge, no system glass.
        var beforeSystemGlass = false
    }

    fileprivate struct Staging {
        let size: OverlaySize
        let moment: Double
        let reducesTransparency: Bool
        let increasesContrast: Bool
        let screen: NSRect
        let beforeSystemGlass: Bool
        let nameUnderWave: Bool
    }

    /// A staged window's SwiftUI content, and what stands in a picture for the face behind it,
    /// which the window server draws.
    struct Staged {
        let content: NSView
        /// The window's size. The content must have it too.
        let size: NSSize
        let drawnFace: OverlayFace
        let hasSystemGlass: Bool
        /// The glass's tint, or the themed face's colour; nil for the blur that stands in for
        /// glass before macOS 26, which has neither.
        let fill: NSColor?
        let textAreaHeight: CGFloat
        let textScrolls: Bool
    }

    /// Build the real window in `scene`, fitted as on a screen of `screen` points. It is never
    /// ordered front, and no setting is stored: the state is set directly, past the setters
    /// that write files.
    func stage(_ scene: Scene, screen: NSSize) -> Staged? {
        if let old = window {
            isRebuilding = true
            old.close()
            isRebuilding = false
        }
        letGo()
        viewGeneration += 1   // nothing of the last scene's views is taken
        freshWork?.cancel()
        freshWork = nil
        staging = Staging(size: OverlaySize(width: scene.width, height: scene.height), moment: scene.moment,
                          reducesTransparency: scene.reducesTransparency,
                          increasesContrast: scene.increasesContrast,
                          screen: NSRect(origin: .zero, size: screen),
                          beforeSystemGlass: scene.beforeSystemGlass,
                          nameUnderWave: scene.nameUnderWave)
        analyzerStyle = scene.style
        face = scene.face
        interactionMode = scene.mode
        transcriptLines = OverlayText.clampPinned(scene.pinned)
        lines = scene.texts.suffix(OverlayText.maxPinned).enumerated().map { Line(id: $0.offset + 1, text: $0.element) }
        nextLineId = lines.count
        freshLineId = scene.newestIsFresh ? lines.last?.id : nil
        isTTSPlaying = scene.speaking
        callerName = SpeakerName.cleaned(scene.from)
        statusText = scene.message
        statusIsError = scene.messageIsError
        recorderState = scene.recorder
        currentRecorder.state = scene.recorder
        currentRecorder.wave = WaveLevels(showing: scene.levels)
        isHovered = scene.hovered
        buildWindow()
        guard let w = window, let face = w.contentView, let content = contentHost else { return nil }
        // The views report their heights while they are laid out, and the window takes them.
        for _ in 0..<5 {
            face.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let fill: NSColor?
        switch (drawnFace, hasSystemGlass) {
        case (.glass, true): fill = OWGlass.tint(in: w.effectiveAppearance)
        case (.glass, false): fill = nil
        case (.themed, _): fill = Self.faceplateColor(opaque: reducesTransparency, in: w.effectiveAppearance)
        }
        return Staged(content: content, size: w.frame.size, drawnFace: drawnFace, hasSystemGlass: hasSystemGlass,
                      fill: fill, textAreaHeight: textAreaHeight, textScrolls: textScrolls)
    }
}

// MARK: - Measured heights

/// The height of the row with the badge and the wave (or a message in full).
private struct TopHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The height the dictated text needs at the window's width. Zero when none is shown.
private struct TextHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private extension View {
    /// Reports this view's own height through `key`.
    func reportsHeight<K: PreferenceKey>(_ key: K.Type) -> some View where K.Value == CGFloat {
        background(GeometryReader { geo in Color.clear.preference(key: key, value: geo.size.height) })
    }
}

// MARK: - Overlay View

struct OverlayView: View {
    /// The overlay is the single source of truth, the live recorder included (`currentRecorder`):
    /// a recorder passed in at init would be frozen at the moment the hosting view was made.
    @ObservedObject var overlay: TranscriptionOverlay
    /// Which of the overlay's view trees this is: heights from an older one are not taken.
    let generation: Int
    @State private var copiedLineId: Int?
    /// The rows kept and the pointer's height on screen when the grip's drag began.
    @State private var gripStart: (lines: Int, y: CGFloat)?

    /// Vertical drag distance (pts) that steps the overlay by one kept dictation.
    private static let lineStep: CGFloat = 27

    var body: some View {
        let recorder = overlay.currentRecorder
        Group {
            if overlay.analyzerStyle == .wave {
                waveLayout(recorder: recorder)
            } else {
                analyzerLayout(recorder: recorder)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(faceEdge.allowsHitTesting(false))
        .onHover { overlay.isHovered = $0 }
    }

    /// A solid face and the blur that stands in for glass get an edge; the system's glass and
    /// the themed face bring their own.
    @ViewBuilder
    private var faceEdge: some View {
        let shape = RoundedRectangle(cornerRadius: OverlayMetrics.faceRadius, style: .continuous)
        if overlay.reducesTransparency {
            shape.strokeBorder(OWColor.line, lineWidth: 1)
        } else if overlay.onGlass, !overlay.hasSystemGlass {
            shape.strokeBorder(OWColor.ink.opacity(0.12), lineWidth: 1)
        }
    }

    /// The fill of a plate: on glass every mark sits on the page colour; the themed face is
    /// that colour already.
    private func plate(_ opacity: Double) -> Color {
        overlay.onGlass ? OWColor.page.opacity(overlay.plate(opacity)) : Color.clear
    }

    // LED Bars / Graph / Curtain: marquee and bands. Their colours were made for a dark face,
    // so on glass they keep a dark plate.
    private func analyzerLayout(recorder: AudioRecorder) -> some View {
        let plated = overlay.onGlass
        let dark = OWTheme.creamDarkPage
        return ZStack(alignment: .bottom) {
            WaveformBar(recorder: recorder, isTTSPlaying: overlay.isTTSPlaying,
                        statusIsError: overlay.statusIsError, statusText: overlay.statusText,
                        style: overlay.analyzerStyle, onDarkPlate: plated)
            if overlay.interactionMode == .handsFree {
                SilenceProgressBar(recorder: recorder)
                    .frame(height: 1.5)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 3)
            }
        }
        .background(plated
            ? RoundedRectangle(cornerRadius: OverlayMetrics.plateRadius, style: .continuous)
                .fill(Color.ow(dark, dark).opacity(overlay.plate(OverlayMetrics.analyzerPlate)))
            : nil)
        .padding(plated ? OverlayMetrics.edge : 0)
    }

    // Wave: the badge and the wave, the dictated text under them, the grip on hover.
    private func waveLayout(recorder: AudioRecorder) -> some View {
        let shown = overlay.shownLines
        return VStack(alignment: .leading, spacing: 0) {
            OverlayTopRow(overlay: overlay)
                .fixedSize(horizontal: false, vertical: true)
                .reportsHeight(TopHeightKey.self)
            if !shown.isEmpty {
                textArea(shown)
                    .padding(.horizontal, OverlayMetrics.edge)
                    .padding(.bottom, OverlayMetrics.edge)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The themed face is a panel of the page colour, as before 2.2.0.
        .background(overlay.onGlass ? Color.clear : OWColor.page.opacity(overlay.reducesTransparency ? 1 : 0.98))
        .overlay(alignment: .top) { grip }
        .onPreferenceChange(TopHeightKey.self) { overlay.noteMeasured(top: $0, from: generation) }
        .onPreferenceChange(TextHeightKey.self) { overlay.noteMeasured(text: $0, from: generation) }
    }

    /// The dictated text, wrapped and in full. It is measured at its natural height, which the
    /// window then takes; past half the screen it scrolls here, the newest dictation on top.
    private func textArea(_ shown: [TranscriptionOverlay.Line]) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            textPlate(shown)
                .fixedSize(horizontal: false, vertical: true)
                .reportsHeight(TextHeightKey.self)
                // Room to scroll the last line clear of the fade at the bottom edge.
                .padding(.bottom, overlay.textScrolls ? 16 : 0)
        }
        .scrollDisabled(!overlay.textScrolls)
        .frame(height: max(overlay.textAreaHeight, 0))
        .mask(VStack(spacing: 0) {
            Rectangle()
            // More below: the text fades out at the bottom edge.
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: overlay.textScrolls ? 16 : 0)
        })
    }

    private func textPlate(_ shown: [TranscriptionOverlay.Line]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, line in
                if index > 0 {
                    Rectangle()
                        .fill(OWColor.ink.opacity(0.12))
                        .frame(height: 1)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 4.5)
                }
                OverlayLineRow(line: line, isCopied: copiedLineId == line.id) { copy(line) }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: OverlayMetrics.plateRadius, style: .continuous)
            .fill(plate(OverlayMetrics.textPlate)))
    }

    private func copy(_ line: TranscriptionOverlay.Line) {
        // The release that ends a move of the overlay is not a click on the row under it.
        guard !overlay.pressMoved else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(line.text, forType: .string)
        withAnimation(.easeIn(duration: 0.1)) { copiedLineId = line.id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.easeOut(duration: 0.2)) {
                if copiedLineId == line.id { copiedLineId = nil }
            }
        }
    }

    /// The grip: shown while the pointer is over the overlay, at the top centre, over the
    /// content (it takes no height). Dragged up, more of the last dictations stay in view.
    @ViewBuilder
    private var grip: some View {
        VStack(spacing: 2) {
            if overlay.isHovered || gripStart != nil {
                ZStack(alignment: .top) {
                    Capsule().fill(OWColor.page.opacity(overlay.plate(OverlayMetrics.casing)))
                        .frame(width: 31, height: 6)
                        .padding(.top, 1.5)
                    Capsule().fill(OWColor.inkSoft)
                        .frame(width: 28, height: 3)
                        .padding(.top, 3)
                }
                .frame(width: OverlayMetrics.gripWidth, height: OverlayMetrics.gripHeight, alignment: .top)
                .contentShape(Rectangle())
                .gesture(gripDrag)
                .onHover { inside in
                    // NSCursor.set() is idempotent: no push/pop stack to leak if the grip goes
                    // away under the pointer without a last onHover(false).
                    if inside { NSCursor.resizeUpDown.set() } else if gripStart == nil { NSCursor.arrow.set() }
                }
                .help("Drag up or down: how many of the last dictations stay in view")
                .accessibilityLabel("Dictations kept in view")
                .accessibilityValue(OverlayText.pinnedLabel(overlay.transcriptLines))
                .transition(.opacity)
            }
            if gripStart != nil {
                // With no dictation yet, nothing else shows what the drag has set.
                Text(OverlayText.pinnedLabel(overlay.transcriptLines))
                    .font(.custom("Outfit", size: 10))
                    .foregroundColor(OWColor.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(OWColor.page.opacity(overlay.plate(0.95))))
            }
        }
        .animation(.easeInOut(duration: 0.12), value: overlay.isHovered)
    }

    /// Read in screen coordinates: the window's top edge moves with every step, so a distance
    /// measured inside the window would swing back and forth.
    private var gripDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                let y = NSEvent.mouseLocation.y
                if gripStart == nil {
                    gripStart = (overlay.transcriptLines, y)
                    overlay.isGripDragging = true
                }
                guard let start = gripStart else { return }
                let steps = Int(((y - start.y) / Self.lineStep).rounded())   // up is more
                let next = OverlayText.clampPinned(start.lines + steps)
                if next != overlay.transcriptLines { overlay.transcriptLines = next }
            }
            .onEnded { _ in
                gripStart = nil
                overlay.isGripDragging = false
                overlay.persistTranscriptLines()
                overlay.applyHeight()
                overlay.updatePresence()   // out of the user's hand
            }
    }
}

// MARK: - The row with the badge and the wave

/// What the overlay is doing: a badge and the wave, or a message in full in the wave's place.
/// Reads the overlay only, never the recorder: only the wave itself has to be drawn again for
/// what the microphone gives.
struct OverlayTopRow: View {
    @ObservedObject var overlay: TranscriptionOverlay

    private var badge: OverlayBadge {
        let recorder: OverlayBadge.Recorder
        switch overlay.recorderState {
        case .idle: recorder = .idle
        case .recording: recorder = .recording
        case .uploading: recorder = .transcribing
        case .listening: recorder = .listening
        }
        return OverlayBadge.current(recorder: recorder, speaking: overlay.isTTSPlaying,
                                    hasStatus: overlay.statusText != nil, statusIsError: overlay.statusIsError)
    }

    /// A message is shown in full, in place of the wave: the end of the sentence is where it
    /// says what to do. A recording keeps its wave.
    private var message: String? {
        overlay.recorderState == .recording ? nil : overlay.statusText
    }

    private var casing: Double { overlay.plate(OverlayMetrics.casing) }

    /// Who speaks, while the row says so.
    private var callerName: String? {
        OverlaySpeaker.shown(callerName: overlay.callerName, reading: overlay.isTTSPlaying,
                             recording: overlay.recorderState == .recording, hasMessage: message != nil)
    }

    var body: some View {
        // The row makes room for the name inside its own height. Not so in the other layout.
        let isLow = callerName != nil && !overlay.nameUnderWave
        Group {
            if let message {
                HStack(alignment: .top, spacing: 8) {
                    OverlayBadgeView(badge: badge, showsWord: false, theme: ThemeManager.shared.theme)
                        .padding(.top, 4)   // level with the first line of the message
                    Text(message)
                        .font(.custom("Outfit", size: 11))
                        .lineSpacing(1)
                        .foregroundColor(OWColor.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: OverlayMetrics.textMeasure, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(textPlate)
                }
            } else {
                HStack(alignment: overlay.nameUnderWave ? .top : .center, spacing: 8) {
                    OverlayBadgeView(badge: badge, showsWord: overlay.isWide, theme: ThemeManager.shared.theme)
                        .padding(.top, overlay.nameUnderWave ? 4 : 0)   // level with the wave, not with both
                    VStack(alignment: .leading, spacing: OverlayMetrics.nameGap) {
                        OverlayWave(recorder: overlay.currentRecorder,
                                    speaking: overlay.isTTSPlaying && overlay.recorderState == .idle,
                                    onScreen: overlay.isOnScreen, onGlass: overlay.onGlass, casing: casing,
                                    theme: ThemeManager.shared.theme, stillMoment: overlay.stillMoment)
                            .frame(height: isLow ? OverlayMetrics.namedWaveHeight : OverlayMetrics.waveHeight)
                            .frame(maxWidth: .infinity)
                        if let callerName { nameLine(callerName) }
                    }
                }
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .padding(.vertical, isLow ? OverlayMetrics.namedEdge : 8)
        .frame(maxWidth: .infinity, minHeight: OverlayMetrics.rowHeight, alignment: .leading)
        .overlay(alignment: .bottom) {
            // Hands-free: the pause that ends a recording, counted under the wave. Empty while a
            // reply is read, and in the way of the name.
            if overlay.interactionMode == .handsFree, message == nil, callerName == nil {
                SilenceProgressBar(recorder: overlay.currentRecorder,
                                   track: overlay.onGlass ? OWColor.page.opacity(casing) : OWColor.line,
                                   fill: overlay.onGlass ? OWColor.accentDeep : OWColor.accent)
                    .frame(height: 2)
                    .padding(.leading, 36)
                    .padding(.trailing, 12)
                    .padding(.bottom, 3)
            }
        }
        .contentShape(Rectangle())
        .help(tooltip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open Whisperer")
        .accessibilityValue(message ?? OverlaySpeaker.state(badge.word.isEmpty ? "Ready" : badge.word, callerName: callerName))
    }

    /// The plate under text: on glass only, the themed face is that colour already.
    private var textPlate: some View {
        RoundedRectangle(cornerRadius: OverlayMetrics.plateRadius, style: .continuous)
            .fill(overlay.onGlass ? OWColor.page.opacity(overlay.plate(OverlayMetrics.textPlate)) : Color.clear)
    }

    /// "From atlas", on a plate that starts where the wave does. A name too long for the row ends in
    /// "…"; the tooltip has all of it. Another program wrote it: drawn as it is (`verbatim`), so no part
    /// of it becomes a link, at a height of its own and cut there, so no script and no accent moves
    /// the window or reaches the wave.
    private func nameLine(_ name: String) -> some View {
        Text(verbatim: OverlaySpeaker.line(name))
            .font(.custom("Outfit", size: 11))
            .foregroundColor(OWColor.ink)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: OverlayMetrics.nameHeight)
            .background(textPlate)
            .clipped()
    }

    /// The words the narrow overlay has no room for.
    private var tooltip: String {
        let key = overlay.pttKeyLabel
        switch badge {
        case .recording:
            switch overlay.interactionMode {
            case .holdToTalk: return "Recording. Release \(key) to stop."
            case .pressToTalk: return "Recording. Press \(key) to stop."
            case .handsFree: return "Recording. A pause ends it."
            }
        case .idle: return "Open Whisperer. Drag to move it."
        case .loading, .problem: return overlay.statusText ?? ""
        case .transcribing, .speaking, .listening: return OverlaySpeaker.state(badge.word, callerName: callerName)
        }
    }
}

/// The state, as a symbol on a disc of the page colour; with its word where there is room.
struct OverlayBadgeView: View {
    let badge: OverlayBadge
    /// The overlay is wide enough for the word. The slot keeps its width for every state, so the
    /// wave does not jump when the state changes.
    let showsWord: Bool
    /// Not read: with it, a change of theme makes SwiftUI draw the badge again. Its other two
    /// inputs stay the same then, and the body was skipped, old colours and all.
    let theme: OWTheme

    private var color: Color {
        switch badge {
        case .idle: return OWColor.live
        case .recording: return OWColor.recording
        case .transcribing, .loading: return OWColor.warn
        case .speaking, .listening: return OWColor.accentDeep
        case .problem: return OWColor.danger
        }
    }

    var body: some View {
        let word = showsWord ? badge.word : ""
        HStack(spacing: 4) {
            Image(systemName: badge.symbol)
                // The resting dot is small, as the dot it replaces was.
                .font(.system(size: badge == .idle ? 7 : 10, weight: .semibold))
                .foregroundColor(color)
                .frame(width: OverlayMetrics.badgeSize, height: OverlayMetrics.badgeSize)
            if !word.isEmpty {
                Text(word)
                    .font(.custom("Outfit", size: 11))
                    .foregroundColor(OWColor.ink)
                    .lineLimit(1)
                    .padding(.trailing, 8)
            }
        }
        .background(Capsule().fill(OWColor.page))
        .frame(width: showsWord ? OverlayMetrics.badgeSlotWide : OverlayMetrics.badgeSize, alignment: .leading)
        .accessibilityHidden(true)
    }
}

// MARK: - Overlay Line Row (the dictated text)

/// One dictation, wrapped and in full. The whole row copies it.
struct OverlayLineRow: View {
    let line: TranscriptionOverlay.Line
    let isCopied: Bool
    let onTap: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onTap) {
            Text(line.text)
                .font(.custom("Outfit", size: 12))
                .lineSpacing(1)
                .foregroundColor(OWColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: OverlayMetrics.textMeasure, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovered ? OWColor.ink.opacity(0.08) : Color.clear))
                .overlay(alignment: .topTrailing) {
                    if isCopied || isHovered {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.clipboard")
                            .font(.system(size: 10, weight: isCopied ? .bold : .regular))
                            .foregroundColor(isCopied ? OWColor.accentDeep : OWColor.inkSoft)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(OWColor.page))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Click to copy this dictation")
        .accessibilityHint(isCopied ? "Copied" : "Copies this dictation")
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) { isHovered = hovering }
            // Idempotent set() (not push/pop): rows are replaced as new dictations arrive,
            // which can drop the hover-exit.
            if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
    }
}

// MARK: - Analyzer styles (LED Bars, Graph, Curtain)

struct WaveformBar: View {
    @ObservedObject var recorder: AudioRecorder
    @ObservedObject private var playbackMeter = PlaybackLevelMeter.shared
    var isTTSPlaying: Bool = false
    /// Paints the marquee danger-red while a problem is reported (the words live in the menu).
    var statusIsError: Bool = false
    /// Non-nil while a status word ("Loading…"/error) should take over the grid as a marquee.
    var statusText: String? = nil
    /// Active analyzer style — which renderer fills the display area.
    var style: OverlayStyle = .defaultStyle
    /// Drawn on the dark plate these styles keep on glass: the marquee takes its colours from
    /// the dark palette they were made for, whatever the theme, and its dots have no glow.
    var onDarkPlate: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Reduce Motion: a fixed picture while recording or speaking, blank otherwise. Both are kept,
    /// not built each time: an unchanged value is what stops SwiftUI from redrawing on every level.
    private static let stillPicture = OverlayWave.stillLevels(count: SpectrumBands.bandCount).map { Float($0) }
    private static let blankPicture = [Float](repeating: 0, count: SpectrumBands.bandCount)
    private var stillBands: [Float] {
        recorder.state == .recording || (isTTSPlaying && recorder.state == .idle) ? Self.stillPicture : Self.blankPicture
    }

    private var marqueeColor: Color {
        guard onDarkPlate else { return statusIsError ? OWColor.danger : OWColor.accent }
        let dark = OWTheme.cream.palettes.dark
        return statusIsError ? Color.ow(dark.recording, dark.recording) : Color.ow(dark.accent, dark.accent)
    }

    var body: some View {
        // Analyzer display — one of the selectable styles (SpectrumStyles.swift).
        // A status word takes over the area as an LED marquee when present.
        // (The REC lamp retired 2026-07-17: the live mic spectrum itself is the
        // recording indication.)
        Group {
            if statusText != nil {
                // A problem stays until it is solved: its word stands still. Scrolling, it
                // redrew the overlay eight times a second for as long as that took.
                marquee(word: statusIsError ? "ERROR" : "LOADING", color: marqueeColor,
                        still: reduceMotion || statusIsError)
            } else {
                let live = (isTTSPlaying && recorder.state == .idle)
                    ? playbackMeter.spectrumBands : recorder.spectrumBands
                // Idle (all-zero bands) renders a blank, paused canvas — the
                // overlay stays quiet when nothing is happening (Hakan's call,
                // 2026-07-20, reversing 90cc1ac's STANDBY marquee).
                let bands = reduceMotion ? stillBands : live.isEmpty
                    ? [Float](repeating: 0, count: SpectrumBands.bandCount) : live
                switch style {
                case .wave: EmptyView()   // drawn by `OverlayTopRow`
                case .ledBars: LEDBarsStyleView(bands: bands, still: reduceMotion)
                case .graph: GraphStyleView(bands: bands, still: reduceMotion)
                case .curtain: CurtainStyleView(bands: bands)
                }
            }
        }
    }

    // MARK: - Status Marquee

    /// Marquee window width in dot-matrix cell columns — its own constant now
    /// (the old code borrowed the vintage spectrum's band count).
    private static let marqueeColumns = 24

    /// LED marquee: scrolls the status word across the cell grid, right to left,
    /// with a full blank grid-width lead-in/out. ~8 columns/second. `still`: the whole word,
    /// standing.
    @ViewBuilder
    private func marquee(word: String, color: Color, still: Bool) -> some View {
        let columns = DotMatrix.columns(for: word)
        if still {
            matrix(window: columns, color: color)
        } else {
            TimelineView(.periodic(from: .now, by: 0.12)) { timeline in
                let gridWidth = Self.marqueeColumns
                let cycle = columns.count + gridWidth
                let step = Int(timeline.date.timeIntervalSinceReferenceDate / 0.12) % cycle
                let window: [[Bool]] = (0..<gridWidth).map { cell in
                    let index = step - gridWidth + cell
                    return (index >= 0 && index < columns.count)
                        ? columns[index]
                        : Array(repeating: false, count: DotMatrix.rows)
                }
                matrix(window: window, color: color)
            }
        }
    }

    /// Renders a cell-column window of 7-row dot-matrix cells: lit dots bloom,
    /// unlit cells stay transparent (the vintage ghost sockets retired with the
    /// gold grid, keeping the marquee style-agnostic).
    private func matrix(window: [[Bool]], color: Color) -> some View {
        GeometryReader { geo in
            let columnWidth = geo.size.width / CGFloat(window.count)
            let gap = min(4, columnWidth / 2)   // a whole still word has twice the marquee's columns
            let segmentHeight = (geo.size.height - CGFloat(DotMatrix.rows - 1) * 2) / CGFloat(DotMatrix.rows)
            HStack(spacing: 0) {
                ForEach(0..<window.count, id: \.self) { columnIndex in
                    VStack(spacing: 2) {
                        ForEach(0..<DotMatrix.rows, id: \.self) { row in
                            let isLit = window[columnIndex][row]
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(isLit ? color : Color.clear)
                                .shadow(color: isLit && !onDarkPlate ? color.opacity(0.7) : .clear, radius: 2.5)
                                .frame(height: max(segmentHeight, 0))
                        }
                    }
                    .frame(width: max(columnWidth - gap, 1))
                    .padding(.horizontal, gap / 2)
                }
            }
        }
        .clipped()
    }

}

// MARK: - The wave

/// Vertical bars mirrored around the centre line: the last levels the microphone gave while
/// recording, a synthesized blend of sines while a reply is read, a row of dots at rest.
///
/// On glass each bar is one solid colour inside a casing of the page colour, so it reads over
/// any backdrop; on the themed face it keeps the gradients of 1.6.0. The recorder does not publish
/// its levels: this view reads them on its own clock.
struct OverlayWave: View {
    @ObservedObject var recorder: AudioRecorder
    /// A reply is being read and nothing is recorded.
    var speaking: Bool
    /// The overlay's window is on screen. A `TimelineView` runs on in a window that is not, and
    /// Hands-Free listens for hours.
    var onScreen: Bool
    var onGlass: Bool
    /// The opacity of the casing around each bar on glass.
    var casing: Double
    /// Not read: a new theme must compare unequal, so the bars are drawn again in its colours.
    var theme: OWTheme
    /// For a picture: draw the speaking wave as it is at this moment, not now.
    var stillMoment: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How the bars are coloured.
    enum Look {
        /// Recording, or reading a reply.
        case active
        /// Hands-free, waiting for the start word.
        case listening
        /// Transcribing.
        case working
        case rest
    }

    // Computed, NOT `static let`. A `static let` is evaluated once per process, which would
    // freeze the palette at whichever theme was active when the overlay first drew: the bars
    // stayed gold after switching to Dark or Sky, until relaunch.
    private static var waveColors: [Color] {
        [OWColor.accent.opacity(0.55), OWColor.accent, OWColor.accentDeep]
    }
    private static var idleColors: [Color] {
        [OWColor.inkFaint, OWColor.inkSoft, OWColor.inkFaint]
    }
    private static var listeningColors: [Color] {
        [OWColor.accent, OWColor.accentDeep, OWColor.accent]
    }

    private var look: Look {
        switch recorder.state {
        case .recording: return .active
        case .listening: return .listening
        case .uploading: return .working
        case .idle: return .rest
        }
    }

    var body: some View {
        // `Canvas`, not `Shape.fill`. Both moving branches redraw constantly — the speaking
        // animation for the whole reply, the recording wave while the microphone is open —
        // and a Shape rebuilds a 50-bar `Path` *and* a fresh view identity to diff on every one
        // of those frames. Measured 2026-09-06: while a reply played, the app used ~14.9% of a
        // core with the overlay visible and 4.1% with it hidden.
        if reduceMotion {
            let active = recorder.state == .recording || speaking
            StillWave(look: active ? .active : look, levels: active ? Self.stillLevels(count: Self.levelCount) : Self.flat,
                      onGlass: onGlass, casing: casing, theme: theme)
        } else if speaking {
            TimelineView(.animation(minimumInterval: Self.frameInterval)) { timeline in
                Canvas { context, size in
                    let time = stillMoment ?? timeline.date.timeIntervalSinceReferenceDate
                    Self.draw(Self.ttsLevels(count: Self.levelCount, time: time), look: .active,
                              in: &context, size: size, onGlass: onGlass, casing: casing)
                }
            }
        } else {
            TimelineView(.animation(
                minimumInterval: recorder.state == .listening ? Self.listeningFrameInterval : Self.frameInterval,
                paused: !recorder.isOpen || !onScreen)
            ) { _ in
                let levels = recorder.wave.shown(at: ProcessInfo.processInfo.systemUptime,
                                                 listening: recorder.state == .listening).map { CGFloat($0) }
                Canvas { context, size in
                    Self.draw(levels, look: look, taper: .newestLast,
                              in: &context, size: size, onGlass: onGlass, casing: casing)
                }
            }
        }
    }

    /// Reduce Motion: a fixed wave while recording or speaking, a row of dots otherwise; the
    /// badge says which. A view of its own, so the recorder's level updates leave it unchanged
    /// and nothing is redrawn.
    private struct StillWave: View, Equatable {
        let look: Look
        let levels: [CGFloat]
        let onGlass: Bool
        let casing: Double
        let theme: OWTheme

        var body: some View {
            Canvas { context, size in
                OverlayWave.draw(levels, look: look, in: &context, size: size, onGlass: onGlass, casing: casing)
            }
        }
    }

    private static let levelCount = 50
    private static let flat = [CGFloat](repeating: 0, count: levelCount)

    private static func draw(_ levels: [CGFloat], look: Look, taper: WaveTaper = .symmetric,
                             in context: inout GraphicsContext, size: CGSize, onGlass: Bool, casing: Double) {
        if onGlass {
            // The casing first: the same bars, a point larger all round, in the page colour.
            context.fill(bars(levels: levels, size: size, taper: taper, outset: 1),
                         with: .color(OWColor.page.opacity(casing)))
            let color = look == .active || look == .listening ? OWColor.accentDeep : OWColor.inkSoft
            context.fill(bars(levels: levels, size: size, taper: taper), with: .color(color))
        } else {
            context.opacity = look == .working ? 0.5 : look == .rest ? 0.4 : 1
            let colors = look == .active ? waveColors : look == .listening ? listeningColors : idleColors
            context.fill(bars(levels: levels, size: size, taper: taper),
                         with: .linearGradient(Gradient(colors: colors), startPoint: .zero,
                                               endPoint: CGPoint(x: size.width, y: 0)))
        }
    }

    /// The bars for the last levels that fit: 2 pt wide with 2 pt between them, centred; at a
    /// width that holds them all they spread out, and grow to 4 pt at most. Narrower at the ends,
    /// as `taper` says. `outset` makes every bar that much larger all round (the casing).
    static func bars(levels: [CGFloat], size: CGSize, taper: WaveTaper, outset: CGFloat = 0) -> Path {
        let width = size.width - 2   // a point each side, for the casing
        guard !levels.isEmpty, width >= 2, size.height > 4 else { return Path() }
        let fit = max(1, Int((width + 2) / 4))
        let shown = levels.suffix(min(levels.count, fit))
        let n = shown.count
        let pitch: CGFloat, barWidth: CGFloat, first: CGFloat
        if n < levels.count {
            pitch = 4
            barWidth = 2
            first = 1 + (width - (CGFloat(n) * pitch - 2)) / 2
        } else {
            pitch = width / CGFloat(n)
            barWidth = min(4, pitch / 2)
            first = 1 + (pitch - barWidth) / 2
        }
        let midY = size.height / 2
        let maxHalf = midY - 1
        var path = Path()
        for (i, level) in shown.enumerated() {
            let half = max(1, min(max(level, 0), 1) * CGFloat(taper.factor(at: i, of: n)) * maxHalf)
            let bar = CGRect(x: first + CGFloat(i) * pitch, y: midY - half, width: barWidth, height: half * 2)
                .insetBy(dx: -outset, dy: -outset)
            // Never more than half the bar: a corner larger than that is refused by CoreGraphics.
            let corner = min(1 + outset, bar.width / 2, bar.height / 2)
            path.addRoundedRect(in: bar, cornerSize: CGSize(width: corner, height: corner))
        }
        return path
    }

    /// Redraw interval of the moving wave, speaking and recording. `TimelineView(.animation)`
    /// quantises to the display refresh, so on a 60 Hz panel this is every third frame — 20 fps.
    /// The redraw rate is what this view costs: every frame recomposites the window. 0.03 (30 fps)
    /// measured ~10 points of a core while speaking; the difference at 20 fps is not visible on
    /// the speaking wave, a smooth blend of sines.
    private static let frameInterval: Double = 0.05
    /// While Hands-Free only listens for its start word, which can last for hours. The row moves
    /// one bar for each redraw then (`WaveLevels.listeningBlocks`).
    private static let listeningFrameInterval: Double = 0.1

    /// The shape shown instead of a moving one when the user has Reduce Motion on.
    static func stillLevels(count: Int) -> [CGFloat] { ttsLevels(count: count, time: 0) }

    /// Sine-blended levels for the TTS "speaking" animation. The three speeds are 1.6 times those
    /// of 2.2.0 (the owner, 26 Dec 2026: "a little faster"). No more frames a second for it.
    private static func ttsLevels(count: Int, time: Double) -> [CGFloat] {
        (0..<count).map { i in
            let t = Double(i) / Double(max(count - 1, 1))
            let w1 = sin(time * 4.8 + t * .pi * 4) * 0.35
            let w2 = sin(time * 2.88 + t * .pi * 2.5) * 0.25
            let w3 = sin(time * 8.0 + t * .pi * 7) * 0.1
            return CGFloat(max(0.05, (w1 + w2 + w3 + 0.5) * 0.8))
        }
    }
}

// MARK: - Silence Progress Bar

struct SilenceProgressBar: View {
    @ObservedObject var recorder: AudioRecorder
    var track: Color = OWColor.line
    /// Gold reads as "completing a valuable action" (the pause that ends a recording).
    var fill: Color = OWColor.accent

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: !isCounting)) { timeline in
            GeometryReader { geo in
                let progress = silenceProgress(at: timeline.date)
                ZStack(alignment: .leading) {
                    // Track (always visible)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(track)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(fill)
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
        }
    }

    /// Fills only during a pause in a recording; the rest of the time there is nothing to redraw.
    private var isCounting: Bool { recorder.state == .recording && recorder.silenceStart != nil }

    private func silenceProgress(at now: Date) -> CGFloat {
        guard isCounting,
              let start = recorder.silenceStart,
              recorder.silenceThresholdSeconds > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(start)
        return CGFloat(min(max(elapsed / recorder.silenceThresholdSeconds, 0), 1))
    }
}
