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
    static var link: Color { ThemeManager.isGlassTheme ? accentDeep : (ThemeManager.drawsLines ? ink : Color(nsColor: .linkColor)) }
    // Fills
    static var pillFill: Color { token(\.pillFill) }
    static var pickerBg: Color { token(\.pickerBg) }
    static var pickerBorder: Color { token(\.pickerBorder) }
    static var checkboxBorder: Color { token(\.checkboxBorder) }
    // Details of the controls that the glass themes draw in their own way.
    /// The empty part of a slider. On a white card the plain fill is hardly there.
    static var track: Color { ThemeManager.isGlassTheme ? checkboxBorder.opacity(0.4) : (ThemeManager.drawsLines ? pickerBorder : pillFill) }
    /// The edge of a control that opens a list. Softer than a checkbox's, which has nothing but
    /// its edge: here the words and the arrows say what it is.
    static var listBorder: Color { ThemeManager.isGlassTheme ? pickerBorder : (ThemeManager.drawsLines ? pickerBorder : checkboxBorder) }
    /// The arrows on it: the gold that can be seen on a white card.
    static var listArrows: Color { ThemeManager.isGlassTheme ? accentDeep : (ThemeManager.drawsLines ? inkFaint : accent.opacity(0.6)) }
    /// The tick beside the chosen row of a list. `accent` is a fill: on Paper's page it is 2.2:1.
    static var listTick: Color { ThemeManager.drawsLines ? accentDeep : accent }
    /// A value alone in its place: a port, the volume, a count, a version, an engine's name. On the flat page it
    /// is ink among grey text; on a card it is as grey as the text around it.
    static var value: Color { ThemeManager.drawsLines ? ink : inkSoft }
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
    for resource in ["HankenGrotesk-wght", "Fraunces"] {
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
    /// The families as `NSFont` and `Font.custom` know them. A name that is not found is not reported by
    /// SwiftUI, which draws in the system's font instead: the picture modes ask (`missingNote`).
    static let sans = "Hanken Grotesk"
    static let serifFace = "Fraunces Regular"
    static var missingNote: String? {
        let missing = [sans, serifFace].filter { NSFont(name: $0, size: 12) == nil }
        return missing.isEmpty ? nil : "the font \(missing.joined(separator: " and ")) is not there: run it from the app's bundle, or the name in OWFont is wrong"
    }

    /// Global type scale, applied inside every helper below but `overlay`, so all call sites move
    /// together: most pass an explicit size, so scaling here is the only single point that reaches them.
    static let scale: CGFloat = 1.2

    /// Rounded to a whole point: fractional sizes make the bundled faces hint inconsistently
    /// between adjacent labels, which is more visible than the extra fidelity is worth.
    private static func scaled(_ size: CGFloat) -> CGFloat { (size * scale).rounded() }

    /// Titles, in the brand's serif. The bundled cut is one static face, so the weight is in the file and
    /// no `.weight()` changes it. Regular since 1 Jan 2027 (SemiBold through 2.3.1: the owner found the
    /// headers "very bold, taking all focus", saw Medium and Regular side by side, and took Regular).
    /// Another weight: `scripts/fraunces-cut/make.py`.
    static func title(_ size: CGFloat = 15) -> Font { .custom(serifFace, size: scaled(size)) }
    static func serif(_ size: CGFloat = 15) -> Font { .custom(serifFace, size: scaled(size)) }
    /// Everything else that is read.
    static func body(_ size: CGFloat = 13) -> Font { .custom(sans, size: scaled(size)) }
    static func caption(_ size: CGFloat = 10) -> Font { .custom(sans, size: scaled(size)) }

    /// A value: what the user chose or the app measured, alone in its place (a mode, a key, a language, a
    /// port, a version, a count). Not a number inside a sentence. The system's monospaced face, a point
    /// smaller than the label beside it, which makes the two look equally large.
    static func value(_ size: CGFloat = 10) -> Font {
        valuesAreMono ? .system(size: scaled(size), design: .monospaced) : body(size + 1)
    }
    /// The one place that says in which themes. For the themes of lines only: `ThemeManager.drawsLines`.
    private static var valuesAreMono: Bool { true }

    /// The overlay's text. It is always on screen and small, so it is not scaled with the windows. Without
    /// the font's ligatures: they draw a dictated "->" and "<-" as arrows, and what was typed is not an arrow.
    static func overlay(_ size: CGFloat) -> Font {
        guard let font = NSFont(name: sans, size: size) else { return .custom(sans, size: size) }
        let plain = font.fontDescriptor.addingAttributes([.featureSettings: [
            [NSFontDescriptor.FeatureKey(rawValue: kCTFontOpenTypeFeatureTag as String): "liga",
             NSFontDescriptor.FeatureKey(rawValue: kCTFontOpenTypeFeatureValue as String): 0],
        ]])
        return Font(CTFontCreateWithFontDescriptor(plain as CTFontDescriptor, size, nil))
    }
}
