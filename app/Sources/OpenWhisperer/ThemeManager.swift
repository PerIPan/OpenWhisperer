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
        return Look(palettes: theme.palettes, surfaces: OWSurfaces(
            theme: theme,
            reduceTransparency: options.accessibilityDisplayShouldReduceTransparency,
            increaseContrast: options.accessibilityDisplayShouldIncreaseContrast))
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

    /// The titled windows the app made, for a change of theme or display options: these, and no
    /// other window of the process (an alert, a menu, a help bubble), are painted.
    private static let windows = NSHashTable<NSWindow>.weakObjects()

    /// Give a window the app makes the theme's appearance and ground. Every window calls this
    /// once its content is set and before it is shown: without it, a fixed light theme on a Mac in
    /// Dark Mode draws the system's white text on its white cards. `HookTests` checks that each
    /// file making a window calls it.
    static func style(_ window: NSWindow) {
        window.appearance = shared.windowAppearance
        // The overlay has no titlebar, and its face is its ground.
        guard window.styleMask.contains(.titled) else { return }
        window.backgroundColor = .ow(activePalettes.light.page, activePalettes.dark.page)
        windows.add(window)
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
