import Foundation

/// One appearance's colour tokens, as 0xRRGGBB literals.
///
/// Deliberately raw integers rather than SwiftUI `Color`s so the whole theme table stays in
/// dependency-free `OpenWhispererKit` and unit-tests under Command Line Tools. The app maps
/// these to `Color` in `OWColor`.
public struct OWPalette: Sendable, Equatable {
    // Surfaces
    public let page: UInt32
    public let surface: UInt32
    public let line: UInt32
    // Text ramp
    public let ink: UInt32
    public let inkSoft: UInt32
    public let inkFaint: UInt32
    // Accent
    public let accent: UInt32
    public let accentDeep: UInt32
    public let onAccent: UInt32
    // Fills
    public let pillFill: UInt32
    public let pickerBg: UInt32
    public let pickerBorder: UInt32
    public let checkboxBorder: UInt32
    // Status semantics
    public let recording: UInt32
    public let warn: UInt32
    public let live: UInt32

    public init(
        page: UInt32, surface: UInt32, line: UInt32,
        ink: UInt32, inkSoft: UInt32, inkFaint: UInt32,
        accent: UInt32, accentDeep: UInt32, onAccent: UInt32,
        pillFill: UInt32, pickerBg: UInt32, pickerBorder: UInt32, checkboxBorder: UInt32,
        recording: UInt32, warn: UInt32, live: UInt32
    ) {
        self.page = page; self.surface = surface; self.line = line
        self.ink = ink; self.inkSoft = inkSoft; self.inkFaint = inkFaint
        self.accent = accent; self.accentDeep = accentDeep; self.onAccent = onAccent
        self.pillFill = pillFill; self.pickerBg = pickerBg
        self.pickerBorder = pickerBorder; self.checkboxBorder = checkboxBorder
        self.recording = recording; self.warn = warn; self.live = live
    }
}

/// The app's selectable appearances.
///
/// **Light Glass** is the default since 2.2.1 (owner, 26 Dec 2026). It leads the list with **Dark
/// Glass** and **Auto Glass**, which is the one or the other, as the Mac is set. In these three,
/// what is behind a window shows through it (`OWSurfaces`); in every other theme the windows are
/// solid.
///
/// **Cream** is the original Open Whisperer identity and follows the Mac's light and dark setting
/// too, because that is how the app behaved before themes existed. The other five are ports of the
/// Authé design system's palettes (`apps/authe-app/app/globals.css` — `:root`, `.dark`, `.pastel`,
/// `.champ`, `.sky-champ`), whose OKLCH values were converted to sRGB. A fixed theme deliberately
/// does *not* follow the Mac: picking "Dark" means dark, not "dark unless macOS says otherwise".
///
/// The raw values are what `ui_theme` holds. They are written out, in lowercase, because `parse`
/// lowercases what it reads: the implicit "darkGlass" would never be found again, and picking Dark
/// Glass would give the default.
public enum OWTheme: String, CaseIterable, Sendable, Equatable {
    case lightGlass = "lightglass"
    case darkGlass = "darkglass"
    case autoGlass = "autoglass"
    case cream
    case light
    case dark
    case pastel
    case champagne
    case sky

    /// What a copy with no stored theme gets, so a copy that never chose one moves to it at the
    /// update (as such copies moved to Champagne in 2.0.1). A stored theme is kept.
    public static let `default`: OWTheme = .lightGlass

    public var label: String {
        switch self {
        case .lightGlass: return "Light Glass"
        case .darkGlass: return "Dark Glass"
        case .autoGlass: return "Auto Glass"
        case .cream: return "Cream"
        case .light: return "Light"
        case .dark: return "Dark"
        case .pastel: return "Pastel"
        case .champagne: return "Champagne"
        case .sky: return "Sky"
        }
    }

    /// Whether a theme is light, dark, or the one the Mac is set to.
    public enum Appearance: Sendable, Equatable {
        case followsSystem, light, dark
    }

    /// The appearance the theme's windows take: their system controls, titlebars and any label
    /// without a colour of its own. Exhaustive on purpose, as is `isGlass`: through 2.2.0 a
    /// `default:` stood here, and a new dark theme would silently have had light controls.
    public var appearance: Appearance {
        switch self {
        case .autoGlass, .cream: return .followsSystem
        case .darkGlass, .dark: return .dark
        case .lightGlass, .light, .pastel, .champagne, .sky: return .light
        }
    }

    /// What is behind a window shows through it. How much, and when not: `OWSurfaces`.
    public var isGlass: Bool {
        switch self {
        case .lightGlass, .darkGlass, .autoGlass: return true
        case .cream, .light, .dark, .pastel, .champagne, .sky: return false
        }
    }

    /// A one-line description of the palette, shown under the picker.
    ///
    /// Every fixed theme states that it stays put. Saying so only on the two that follow the Mac
    /// would leave the rule to be inferred from the *absence* of a phrase on the others, which
    /// nobody does — and the app's whole pre-2.0 behaviour was "always matches your Mac", so opting
    /// out of that silently is the one genuinely surprising thing this feature can do.
    public var summary: String {
        switch self {
        case .lightGlass:
            return "What is behind a window shows through it. Text stays on white cards. Stays light whatever your Mac is set to."
        case .darkGlass:
            return "What is behind a window shows through it. Text stays on dark cards. Stays dark whatever your Mac is set to."
        case .autoGlass:
            return "Light Glass or Dark Glass, as your Mac is set."
        case .cream:
            return "The original warm cream and gold. Light or dark, as your Mac is set."
        case .light:
            return "Neutral greys on white. Stays light whatever your Mac is set to."
        case .dark:
            return "Neutral greys on near-black. Stays dark whatever your Mac is set to."
        case .pastel:
            return "Soft blue and rose. Stays fixed whatever your Mac is set to."
        case .champagne:
            return "Cream with champagne gold and a sky-blue tint. Stays fixed whatever your Mac is set to."
        case .sky:
            return "Soft sky blue with a champagne accent. Stays fixed whatever your Mac is set to."
        }
    }

    /// Under the ⓘ of Settings → General → Themes.
    public static let explanation = "The colours of Settings, the app's other windows and the overlay. "
        + "In Light Glass, Dark Glass and Auto Glass, what is behind a window shows through it, and text stays on cards. "
        + "Auto Glass and Cream follow your Mac's light and dark setting; every other theme never changes. "
        + "With Reduce Transparency on in macOS, every window is solid."

    /// Parse a persisted value, falling back to the default for anything unrecognised so a
    /// hand-edited or stale pref can never leave the UI unstyled.
    public static func parse(_ raw: String?) -> OWTheme {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !trimmed.isEmpty, let theme = OWTheme(rawValue: trimmed) else { return .default }
        return theme
    }

    /// The palettes for this theme. They differ only when the theme follows the Mac — every other
    /// theme returns the same palette for both, so it holds its look regardless of the setting.
    public var palettes: (light: OWPalette, dark: OWPalette) {
        switch self {
        case .lightGlass: return (Self.lightGlassPalette, Self.lightGlassPalette)
        case .darkGlass: return (Self.darkGlassPalette, Self.darkGlassPalette)
        case .autoGlass: return (Self.lightGlassPalette, Self.darkGlassPalette)
        case .cream: return (Self.creamLight, Self.creamDark)
        case .light: return (Self.neutralLight, Self.neutralLight)
        case .dark: return (Self.neutralDark, Self.neutralDark)
        case .pastel: return (Self.pastelPalette, Self.pastelPalette)
        case .champagne: return (Self.champagnePalette, Self.champagnePalette)
        case .sky: return (Self.skyPalette, Self.skyPalette)
        }
    }

    /// How strongly a tinted button's own text colour fills its background. `OWThemeChecks` holds
    /// that text to 4.5:1 on it, so a stronger tint needs darker text colours.
    public static let tintOpacity = 0.14

    /// Cream's dark page, exposed so the overlay can keep its historic smoked faceplate for
    /// that theme specifically without reaching into the palette table.
    public static let creamDarkPage: UInt32 = 0x1E1B16

    // MARK: - Palettes

    /// Light Glass. Cool, near-neutral ground with the brand's champagne accent. Its text colours
    /// are stronger than the solid themes': they are read on cards that let about a seventh
    /// of the desktop through (`OWSurfaces`), and `OWThemeChecks` holds each at 4.5:1 there, over a black
    /// and over a white desktop, with no help from the glass's blur.
    static let lightGlassPalette = OWPalette(
        page: 0xF2F5F9, surface: 0xFFFFFF, line: 0xD5DCE5,
        ink: 0x101820, inkSoft: 0x3E4852, inkFaint: 0x4C5661,
        accent: 0xC29E6B, accentDeep: 0x64491F, onAccent: 0x0B1017,
        pillFill: 0xE3E9F0, pickerBg: 0xEEF2F7, pickerBorder: 0xC9D2DD, checkboxBorder: 0x98A5B4,
        recording: 0x9E2F2F, warn: 0x6B4808, live: 0x3A6A2C)

    /// Dark Glass, held to the same.
    static let darkGlassPalette = OWPalette(
        page: 0x14171C, surface: 0x20242B, line: 0x3A414B,
        ink: 0xF4F6F8, inkSoft: 0xC9CFD6, inkFaint: 0xBAC1C9,
        accent: 0xD2B07C, accentDeep: 0xE6C895, onAccent: 0x17130C,
        pillFill: 0x2E343D, pickerBg: 0x2A3039, pickerBorder: 0x444D59, checkboxBorder: 0x667282,
        recording: 0xFFA79B, warn: 0xF0C47C, live: 0x8AD49A)

    /// Open Whisperer's own identity, unchanged from 1.x.
    static let creamLight = OWPalette(
        page: 0xFAF7F1, surface: 0xFFFFFF, line: 0xDCCFB8,
        ink: 0x2A2520, inkSoft: 0x6A6157, inkFaint: 0x786F64,
        // accentDeep darkened from the historic 0x98763F: it is link text ("Grant") on the white
        // card, a button's text on its own tint, and "Speaking..." on the page, and all three
        // need WCAG AA's 4.5:1. Same gold, a shade deeper.
        accent: 0xC0A06A, accentDeep: 0x836334, onAccent: 0x2A2520,
        pillFill: 0xEADFC8, pickerBg: 0xF3EBDD, pickerBorder: 0xE0D4BD, checkboxBorder: 0xCBBFA9,
        recording: 0xCC3D33, warn: 0x8A6122, live: 0x5E8C4E)

    static let creamDark = OWPalette(
        page: 0x1E1B16, surface: 0x2A2520, line: 0x3A332B,
        ink: 0xF3ECDF, inkSoft: 0xB6AC9C, inkFaint: 0x978B7C,
        accent: 0xCBA86A, accentDeep: 0xD8B677, onAccent: 0x211B12,
        pillFill: 0x342D24, pickerBg: 0x332C23, pickerBorder: 0x423A30, checkboxBorder: 0x4A4136,
        recording: 0xE2675A, warn: 0xE0B25C, live: 0x86C06A)

    /// Authé `:root`. Zero-chroma greys; the page is nudged off pure white so the white cards
    /// still read as raised rather than dissolving into the background. The two greys are close
    /// because `inkFaint` can't be lighter and stay readable.
    static let neutralLight = OWPalette(
        page: 0xFAFAFA, surface: 0xFFFFFF, line: 0xE5E5E5,
        ink: 0x0A0A0A, inkSoft: 0x6B6B6B, inkFaint: 0x737373,
        accent: 0x0A0A0A, accentDeep: 0x262626, onAccent: 0xFAFAFA,
        pillFill: 0xF0F0F0, pickerBg: 0xF5F5F5, pickerBorder: 0xE5E5E5, checkboxBorder: 0xD4D4D4,
        recording: 0xCB4242, warn: 0x8A611A, live: 0x4F8A3D)

    /// Authé `.dark`, with its chart-palette red/amber/green for status.
    static let neutralDark = OWPalette(
        page: 0x0A0A0A, surface: 0x171717, line: 0x2E2E2E,
        ink: 0xFAFAFA, inkSoft: 0xA1A1A1, inkFaint: 0x818181,
        accent: 0xFAFAFA, accentDeep: 0xE5E5E5, onAccent: 0x0A0A0A,
        pillFill: 0x262626, pickerBg: 0x262626, pickerBorder: 0x3A3A3A, checkboxBorder: 0x454545,
        recording: 0xE5604D, warn: 0xE0A54D, live: 0x3FB88A)

    /// Authé `.pastel`.
    static let pastelPalette = OWPalette(
        page: 0xEEF6FF, surface: 0xFFFAFC, line: 0xDFD2E2,
        ink: 0x2B3B55, inkSoft: 0x536480, inkFaint: 0x657082,
        accent: 0x3B5D96, accentDeep: 0x2F4A78, onAccent: 0xFCFCFC,
        pillFill: 0xF3E3EA, pickerBg: 0xE7F0F8, pickerBorder: 0xDFD2E2, checkboxBorder: 0xCBBBD0,
        recording: 0xC04646, warn: 0x875E19, live: 0x4F8A6B)

    /// Authé `.champ` — the brand's champagne gold over cream. Its translucent `rgba` tokens
    /// are flattened here against the cream page, since these surfaces are opaque.
    static let champagnePalette = OWPalette(
        page: 0xFBF4EA, surface: 0xFFFFFF, line: 0xCDE6F5,
        ink: 0x162330, inkSoft: 0x465865, inkFaint: 0x627182,
        accent: 0xC29E6B, accentDeep: 0x806339, onAccent: 0x0B1017,
        pillFill: 0xEDF3F5, pickerBg: 0xF2F6F8, pickerBorder: 0xCDE6F5, checkboxBorder: 0xB8D9EC,
        recording: 0xBF4646, warn: 0x8A611A, live: 0x5E8C4E)

    /// Authé `.sky-champ` — sky blue leads and champagne accents, matching the source's
    /// `--primary` / `--accent` split. `accentDeep` carries the champagne (darkened from
    /// `#C29E6B` so it clears AA as link text on the white card surface); an earlier cut used a
    /// darkened sky blue there, which left the theme monochrome despite its name.
    static let skyPalette = OWPalette(
        page: 0xE7F4F9, surface: 0xFFFFFF, line: 0xC5E2F0,
        ink: 0x061D2B, inkSoft: 0x4D616B, inkFaint: 0x627078,
        accent: 0x87D1E8, accentDeep: 0x806339, onAccent: 0x061D2B,
        pillFill: 0xDCEEF6, pickerBg: 0xF0F8FB, pickerBorder: 0xC5E2F0, checkboxBorder: 0xAED6E9,
        recording: 0xBC4545, warn: 0x8A611A, live: 0x4F8A6B)
}
