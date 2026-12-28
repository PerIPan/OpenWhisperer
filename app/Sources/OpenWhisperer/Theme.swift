import AppKit
import SwiftUI
import CoreText
import OpenWhispererKit

// MARK: - Color helpers
//
// Tokens are appearance-aware: a light value and a dark one. They differ only in the themes that
// follow the Mac's light and dark setting (`OWTheme.appearance`).

extension NSColor {
    /// Build an opaque sRGB color from a 0xRRGGBB literal.
    fileprivate convenience init(owHex hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    /// A dynamic color that resolves to `light` in Aqua and `dark` in Dark Aqua, each at its own
    /// opacity.
    static func ow(_ light: UInt32, _ dark: UInt32,
                   opacity: (light: Double, dark: Double) = (1, 1)) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(owHex: isDark ? dark : light).withAlphaComponent(isDark ? opacity.dark : opacity.light)
        }
    }
}

extension Color {
    /// Wrap a dynamic NSColor as a SwiftUI Color (keeps light/dark adaptation).
    static func ow(_ light: UInt32, _ dark: UInt32, opacity: (light: Double, dark: Double) = (1, 1)) -> Color {
        Color(nsColor: .ow(light, dark, opacity: opacity))
    }
}

// MARK: - Design tokens

/// Live colour tokens for the selected theme.
///
/// Every token is a computed `var`, not a `let`: the palette changes at runtime when the user
/// picks a theme, and a stored constant would freeze the launch-time appearance. What they read is
/// observed (`ThemeManager`), so a view that used one in its body is drawn again at a change.
enum OWColor {
    private static var light: OWPalette { ThemeManager.activePalettes.light }
    private static var dark: OWPalette { ThemeManager.activePalettes.dark }

    /// Any of the palette's colours, for a view that is told by the Kit which one to take.
    static func token(_ keyPath: KeyPath<OWPalette, UInt32>) -> Color {
        .ow(light[keyPath: keyPath], dark[keyPath: keyPath])
    }

    /// A token as see-through as this surface is now, in a light window and in a dark one.
    private static func token(_ keyPath: KeyPath<OWPalette, UInt32>,
                              as surface: KeyPath<OWSurfaces.Opacity, Double>) -> Color {
        let surfaces = ThemeManager.surfaces
        return .ow(light[keyPath: keyPath], dark[keyPath: keyPath],
                   opacity: (surfaces.light[keyPath: surface], surfaces.dark[keyPath: surface]))
    }

    // Surfaces. `page` and `surface` are solid in every theme: help bubbles, lists that open, a
    // slider's knob and the overlay's plates are filled with them.
    static var page: Color { token(\.page) }
    static var surface: Color { token(\.surface) }
    /// A card in a window: `surface`, see-through on glass.
    static var card: Color { token(\.surface, as: \.card) }
    /// Behind text in a window that has no card: `page`, see-through on glass (`owPlate`).
    static var plate: Color { token(\.page, as: \.plate) }
    // Lines
    static var line: Color { token(\.line) }
    // Text ramp
    static var ink: Color { token(\.ink) }
    static var inkSoft: Color { token(\.inkSoft) }
    static var inkFaint: Color { token(\.inkFaint) }
    // Accent
    static var accent: Color { token(\.accent) }
    static var accentDeep: Color { token(\.accentDeep) }
    static var onAccent: Color { token(\.onAccent) }
    static var success: Color { accentDeep }
    /// A button drawn as a link. The system's blue, but in a glass theme a colour the contrast checks
    /// cover: the gold of its other details, with Reduce Transparency too.
    static var link: Color { ThemeManager.isGlassTheme ? accentDeep : Color(nsColor: .linkColor) }
    // Fills
    static var pillFill: Color { token(\.pillFill) }
    static var pickerBg: Color { token(\.pickerBg) }
    static var pickerBorder: Color { token(\.pickerBorder) }
    static var checkboxBorder: Color { token(\.checkboxBorder) }
    // Details of the controls that the glass themes draw in their own way.
    /// The empty part of a slider. On a white card the plain fill is hardly there.
    static var track: Color { ThemeManager.isGlassTheme ? checkboxBorder.opacity(0.4) : pillFill }
    /// The edge of a control that opens a list. Softer than a checkbox's, which has nothing but
    /// its edge: here the words and the arrows say what it is.
    static var listBorder: Color { ThemeManager.isGlassTheme ? pickerBorder : checkboxBorder }
    /// The arrows on it: the gold that can be seen on a white card.
    static var listArrows: Color { ThemeManager.isGlassTheme ? accentDeep : accent.opacity(0.6) }
    // Status semantics — warm equivalents of system red/amber/green so dots + badges don't
    // clash with the palette (the system colors are especially jarring in dark mode).
    static var recording: Color { token(\.recording) }
    static var warn: Color { token(\.warn) }
    static var live: Color { token(\.live) }
    static var danger: Color { recording }                    // alias for error states
}

// MARK: - Bundled font registration
//
// Registered as early as possible (App.init) so the custom faces are available before
// SwiftUI composes the first layout pass — otherwise the system fallback gets cached.

// Both call sites (App.init, applicationDidFinishLaunching) run on the main thread, so this
// is never contended; `nonisolated(unsafe)` documents that and silences strict-concurrency.
private nonisolated(unsafe) var owFontsRegistered = false

func registerBundledFonts() {
    guard !owFontsRegistered else { return }
    owFontsRegistered = true
    for resource in ["Outfit-VariableFont_wght", "Fraunces"] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "ttf") else {
            NSLog("OpenWhisperer: bundled font missing: \(resource).ttf")
            continue
        }
        var error: Unmanaged<CFError>?
        if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
            NSLog("OpenWhisperer: font registration failed for \(resource): \(String(describing: error?.takeRetainedValue()))")
        }
    }
}


// MARK: - Brand fonts

enum OWFont {
    /// Global type scale, applied inside every helper below so all ~90 call sites move
    /// together — most pass an explicit size, so scaling here is the only single point that
    /// reaches them.
    ///
    /// The windows had settled on 10–13pt against macOS's 13pt body default, which read as
    /// cramped in windows that had space to spare. This is the one number to turn if it
    /// wants to be more or less; nothing else needs touching.
    ///
    /// Scope note: the transcription overlay and the menubar draw their own text and use no
    /// `OWFont`, so this deliberately does not touch the one surface that is always on
    /// screen and most size-sensitive.
    static let scale: CGFloat = 1.2

    /// Rounded to a whole point: fractional sizes make the bundled faces hint inconsistently
    /// between adjacent labels, which is more visible than the extra fidelity is worth.
    private static func scaled(_ size: CGFloat) -> CGFloat { (size * scale).rounded() }

    /// Brand serif for the wordmark + titled headers. The bundled cut is a single SemiBold static
    /// face (family "Fraunces SemiBold"), so the weight is intrinsic — no `.weight()` needed.
    static func title(_ size: CGFloat = 15) -> Font {
        .custom("Fraunces SemiBold", size: scaled(size))
    }
    static func serif(_ size: CGFloat = 15) -> Font {
        .custom("Fraunces SemiBold", size: scaled(size))
    }
    static func body(_ size: CGFloat = 13) -> Font {
        .custom("Outfit", size: scaled(size))
    }
    static func caption(_ size: CGFloat = 10) -> Font {
        .custom("Outfit", size: scaled(size))
    }
    static func mono(_ size: CGFloat = 11) -> Font {
        .custom("Outfit", size: scaled(size)).monospaced()
    }
}
