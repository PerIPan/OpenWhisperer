import AppKit
import Combine
import Observation
import OpenWhispererKit
import SwiftUI

/// Owns the selected appearance, and paints the windows' ground in it.
///
/// **How a view hears of a change.** `OWColor`'s tokens read `activePalettes` and `surfaces` here,
/// and those are observed: SwiftUI runs every body again that read one of them, at any depth.
/// Through 2.2.0 they were a plain static, and a view was drawn again only when its parent handed
/// it something new. A window that observed `theme` at its root redrew the root and little else:
/// a card's header, whose title had not changed, kept the old theme's colours until its tab was
/// left. Dark on dark, from a light theme to a dark one.
final class ThemeManager: ObservableObject, Observable {
    static let shared = ThemeManager()

    /// The palette in force. Main-thread only, like the rest of the UI.
    static var activePalettes: (light: OWPalette, dark: OWPalette) { shared.look.palettes }
    /// How see-through the windows, their cards and their plates are.
    static var surfaces: OWSurfaces { shared.look.surfaces }
    /// A glass theme is in force, see-through or not: with Reduce Transparency its windows are
    /// solid, and its lines and controls stay its own.
    static var isGlassTheme: Bool { shared.look.isGlassTheme }
    /// The windows are one flat page with lines in place of cards (`OWTheme.structure`).
    static var drawsLines: Bool { shared.look.structure == .lines }
    /// Reduce Transparency is on in macOS. Observed like the others: a view that says so changes
    /// with the switch.
    static var reducesTransparency: Bool { shared.look.reducesTransparency }

    @Published var theme: OWTheme {
        didSet {
            // Also when it is the one in force: picked, it is the user's, and the next change of
            // the default must not move it. Through 2.2.0 nothing was stored then.
            persist()
            guard theme != oldValue else { return }
            apply()
            // The overlay's faceplate holds resolved colours, which SwiftUI never re-evaluates.
            TranscriptionOverlay.shared.refreshTheme()
        }
    }

    private struct Look {
        let palettes: (light: OWPalette, dark: OWPalette)
        let surfaces: OWSurfaces
        let structure: OWTheme.Structure
        let isGlassTheme: Bool
        let reducesTransparency: Bool
    }

    private let registrar = ObservationRegistrar()
    private var currentLook: Look
    /// Written out by hand, not with `@Observable`: that macro and `@Published` exclude each other.
    private var look: Look {
        get {
            registrar.access(self, keyPath: \.look)
            return currentLook
        }
        set { registrar.withMutation(of: self, keyPath: \.look) { currentLook = newValue } }
    }

    private init() {
        let stored = OWTheme.parse(try? String(contentsOf: Paths.uiTheme, encoding: .utf8))
        theme = stored
        currentLook = Self.look(for: stored)
        // "Reduce transparency" and "Increase contrast", switched while a window is open.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.apply() }
    }

    private static func look(for theme: OWTheme) -> Look {
        let options = NSWorkspace.shared
        let reduces = options.accessibilityDisplayShouldReduceTransparency
        return Look(palettes: theme.palettes, surfaces: OWSurfaces(
            theme: theme,
            reduceTransparency: reduces,
            increaseContrast: options.accessibilityDisplayShouldIncreaseContrast),
            structure: theme.structure,
            isGlassTheme: theme.isGlass, reducesTransparency: reduces)
    }

    /// The AppKit appearance a theme's own windows should draw with, or `nil` to follow the
    /// system. A fixed theme needs this so its titlebar, focus rings and scrollbars match the
    /// palette rather than whatever macOS is set to.
    ///
    /// Deliberately **not** `NSApp.appearance`. Setting that styles every window the process
    /// has, including the menubar status item — which must keep following the system menu bar.
    /// Forcing it light against a dark menu bar drew a white block behind the icon.
    var windowAppearance: NSAppearance? {
        switch theme.appearance {
        case .followsSystem: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    // MARK: - Windows

    // Glass in a window was tried on 31 Jul 2026 and reverted the same day, for three faults. What
    // keeps each away now:
    // - Raw desktop in the titlebar: the blur covered only the content. The content now runs under
    //   the titlebar (`.fullSizeContentView`), and the backdrop fills all of it.
    // - No drag region: a press on a point where nothing is drawn goes to the app behind. The
    //   backdrop draws at every point, the window takes every press (`ignoresMouseEvents`), and
    //   the backdrop lets the titlebar move the window.
    // - No visible edge: a window's shadow and rim follow what is drawn in it. Same answer; and
    //   its background is all but clear, not `.clear` (see `groundClear`).
    // The owner has used 2.2.1's windows on a display; none of the three was looked for one by one.

    /// The titled windows the app made, for a change of theme or display options: these, and no
    /// other window of the process (an alert, a menu, a help bubble), are painted.
    private static let windows = NSHashTable<NSWindow>.weakObjects()
    private static let backdrops = NSHashTable<OWBackdropView>.weakObjects()

    /// Behind a backdrop that draws glass. Ghostty, whose terminal has glass behind a titled
    /// window, takes this in place of `.clear`, which gave its window another look.
    private static let groundClear = NSColor.white.withAlphaComponent(0.001)

    /// Give a window the app makes the theme's appearance and ground. Every window calls this
    /// once its content is set and before it is shown: without it, a fixed light theme on a Mac in
    /// Dark Mode draws the system's white text on its white cards. `HookTests` checks that each
    /// file making a window calls it, and has `owWindowBackdrop()` on its root view.
    static func style(_ window: NSWindow) {
        window.appearance = shared.windowAppearance
        // The overlay has no titlebar, and its face is its ground.
        guard window.styleMask.contains(.titled) else { return }
        windows.add(window)
        // In every theme, so that a change of theme moves nothing: the window keeps its size, and
        // its content starts below the titlebar (SwiftUI's safe area). AppKit keeps the content's
        // size when this is set, and so makes the window shorter by its titlebar.
        if !window.styleMask.contains(.fullSizeContentView) {
            let frame = window.frame
            window.styleMask.insert(.fullSizeContentView)
            if window.frame != frame { window.setFrame(frame, display: false) }
        }
        paintGround(of: window)
    }

    /// See-through while the window holds a backdrop and the backdrop draws glass, solid in every
    /// other case. A window made without a backdrop can never show the desktop.
    private static func paintGround(of window: NSWindow) {
        let backdrop = backdrops.allObjects.first { $0.window === window }
        let glass = backdrop != nil && surfaces.isGlass
        backdrop?.paint(surfaces)
        window.isOpaque = !glass
        window.backgroundColor = glass ? groundClear : .ow(activePalettes.light.page, activePalettes.dark.page)
        // The backdrop draws under the title, or the system does. In a theme of lines that is the strip
        // the tabs stand on, and the window stays solid: only the two lines above make it see-through.
        let drawsTitlebar = glass || drawsLines
        window.titlebarAppearsTransparent = drawsTitlebar
        window.titlebarSeparatorStyle = drawsTitlebar ? .none : .automatic
        // Set, even to false, this ends the system's own rule for a see-through window, which lets
        // a press on a transparent point through to the app behind.
        if glass { window.ignoresMouseEvents = false }
        window.invalidateShadow()
    }

    /// A backdrop came into a window, or left `old`. SwiftUI makes it with the window's first
    /// layout, which can be before `style` or after it: whichever comes last paints the ground.
    static func backdropMoved(_ backdrop: OWBackdropView, from old: NSWindow?) {
        backdrops.add(backdrop)
        for window in [old, backdrop.window].compactMap({ $0 }) where windows.contains(window) {
            paintGround(of: window)
        }
    }

    /// Put the theme and the display options in force, and paint the open windows in them.
    private func apply() {
        look = Self.look(for: theme)
        for window in Self.windows.allObjects { Self.style(window) }
    }

    /// Give an alert the windows' appearance: on a light Mac it would open white over Dark Glass.
    /// It stays the system's own, solid.
    static func styleAlert(_ alert: NSAlert) {
        alert.window.appearance = shared.windowAppearance
    }

    private func persist() {
        try? theme.rawValue.write(to: Paths.uiTheme, atomically: true, encoding: .utf8)
    }
}
