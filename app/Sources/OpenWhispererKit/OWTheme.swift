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
    /// The green of a text read aloud: the overlay's wave, and the badge beside it. `live`, but a shade
    /// deeper in the themes whose `live` is too light for thin bars: they need 3:1 on their casing with
    /// a black page behind it (`OWThemeChecks`), and `live` is a sign on a card elsewhere.
    public let speaking: UInt32

    public init(
        page: UInt32, surface: UInt32, line: UInt32,
        ink: UInt32, inkSoft: UInt32, inkFaint: UInt32,
        accent: UInt32, accentDeep: UInt32, onAccent: UInt32,
        pillFill: UInt32, pickerBg: UInt32, pickerBorder: UInt32, checkboxBorder: UInt32,
        recording: UInt32, warn: UInt32, live: UInt32, speaking: UInt32? = nil
    ) {
        self.page = page; self.surface = surface; self.line = line
        self.ink = ink; self.inkSoft = inkSoft; self.inkFaint = inkFaint
        self.accent = accent; self.accentDeep = accentDeep; self.onAccent = onAccent
        self.pillFill = pillFill; self.pickerBg = pickerBg
        self.pickerBorder = pickerBorder; self.checkboxBorder = checkboxBorder
        self.recording = recording; self.warn = warn; self.live = live
        self.speaking = speaking ?? live
    }
}

/// The app's selectable appearances.
///
/// **Auto Glass** is the default from 2.3.0 (owner, 28 Dec 2026). It is **Light Glass** or **Dark
/// Glass**, as the Mac is set, and leads the list with them. In these three, what is behind a window
/// shows through it (`OWSurfaces`); in every other theme the windows are solid. Light Glass was the
/// default of 2.2.1, Champagne from 2.0.1 to 2.2.0.
///
/// **Auto Paper** is **Paper** or **Ink** in the same way (owner, 31 Dec 2026). The three are solid,
/// and their windows are drawn with lines instead of cards (`structure`).
///
/// The order of the cases is the order of the picker, and the default leads it, as in the Mode
/// pickers.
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
    case autoGlass = "autoglass"
    case lightGlass = "lightglass"
    case darkGlass = "darkglass"
    case autoPaper = "autopaper"
    case paper
    case ink
    case cream
    case light
    case dark
    case pastel
    case champagne
    case sky

    /// What a copy with no stored theme gets, so a copy that never chose one moves to it at the
    /// update (as such copies moved to Champagne in 2.0.1 and to Light Glass in 2.2.1). A stored
    /// theme is kept, Light Glass too.
    public static let `default`: OWTheme = .autoGlass

    public var label: String {
        switch self {
        case .lightGlass: return "Light Glass"
        case .darkGlass: return "Dark Glass"
        case .autoGlass: return "Auto Glass"
        case .autoPaper: return "Auto Paper"
        case .paper: return "Paper"
        case .ink: return "Ink"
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
        case .autoGlass, .autoPaper, .cream: return .followsSystem
        case .darkGlass, .ink, .dark: return .dark
        case .lightGlass, .paper, .light, .pastel, .champagne, .sky: return .light
        }
    }

    /// What is behind a window shows through it. How much, and when not: `OWSurfaces`.
    public var isGlass: Bool {
        switch self {
        case .lightGlass, .darkGlass, .autoGlass: return true
        case .autoPaper, .paper, .ink, .cream, .light, .dark, .pastel, .champagne, .sky: return false
        }
    }

    /// How a window is put together.
    public enum Structure: Sendable, Equatable {
        /// Every group of settings stands on a card of its own, on the page.
        case cards
        /// One flat page: a line across the window between two groups, no card, no shadow, and the
        /// marks in the margin, so that every text begins on one edge.
        case lines
    }

    /// Asked by the shared pieces the windows are made of, never by what a window says or does: the
    /// rows, their words and their order are the same in every theme. Exhaustive, as `isGlass` is.
    public var structure: Structure {
        switch self {
        case .autoPaper, .paper, .ink: return .lines
        case .autoGlass, .lightGlass, .darkGlass, .cream, .light, .dark, .pastel, .champagne, .sky: return .cards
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
            return "White cards on frosted glass, edged in champagne gold. What is behind a window shows around them. Stays light whatever your Mac is set to."
        case .darkGlass:
            return "Near-black cards on smoked glass, edged in champagne gold. What is behind a window shows around them. Stays dark whatever your Mac is set to."
        case .autoGlass:
            return "Light Glass or Dark Glass, as your Mac is set."
        case .autoPaper:
            return "Paper or Ink, as your Mac is set."
        case .paper:
            return "Near-black text on flat paper, thin lines in place of cards. Stays light whatever your Mac is set to."
        case .ink:
            return "Warm white text on flat near-black, thin lines in place of cards. Stays dark whatever your Mac is set to."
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

    /// Under the summary, on the page itself, while the windows are not the glass it describes (the
    /// overlay's note is `OverlayFace.filledNote`).
    public func filledNote(reduceTransparency: Bool) -> String? {
        isGlass && reduceTransparency ? "The windows are filled: Reduce Transparency is on in macOS." : nil
    }

    /// Under the ⓘ of Settings → General → Themes.
    public static let explanation = "The colours of Settings, the app's other windows and the overlay. "
        + "In Light Glass, Dark Glass and Auto Glass, what is behind a window shows through it, and text stays on cards and plates of the theme's colour. "
        + "In Auto Paper, Paper and Ink a window is one flat page, with thin lines in place of cards. "
        + "Auto Glass, Auto Paper and Cream follow your Mac's light and dark setting; every other theme never changes. "
        + "With Reduce Transparency on in macOS, every window is filled."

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
        case .autoPaper: return (Self.paperPalette, Self.inkPalette)
        case .paper: return (Self.paperPalette, Self.paperPalette)
        case .ink: return (Self.inkPalette, Self.inkPalette)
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

    // MARK: - Palettes

    // Light Glass and Dark Glass are one design, with the overlay: frosted or smoked glass, plain
    // white or near-black cards on it, and one colour, the champagne gold of the logo. It is the
    // line around every card and under every strip, the marks and the links; `accent` is a fill,
    // with `onAccent` on it, and `accentDeep` the same gold where it has to be read. Everything
    // else is neutral, so whatever colour comes through the glass is the desktop's own.
    //
    // Text is read on cards that let about a twentieth of the desktop through (`OWSurfaces`), and
    // `OWThemeChecks` holds each pair at 4.5:1 there, over a black and over a white desktop, with no
    // help from the glass's blur. A checkbox's edge is held at 3:1; the lines are not.
    //
    // `warn` is more orange than in the solid themes, away from `accentDeep`: beside gold links, an
    // amber warning reads as one more link.

    /// Light Glass: white cards, a page a shade warmer than white, near-black text.
    static let lightGlassPalette = OWPalette(
        page: 0xF8F7F5, surface: 0xFFFFFF, line: 0xDCCFB9,
        ink: 0x15181E, inkSoft: 0x434953, inkFaint: 0x5C626C,
        accent: 0xC8A672, accentDeep: 0x78581F, onAccent: 0x17130C,
        pillFill: 0xEFECE6, pickerBg: 0xFBFAF8, pickerBorder: 0xBDB19B, checkboxBorder: 0x8F8776,
        recording: 0xB02A2A, warn: 0x8E4E00, live: 0x2F7D46)

    /// Dark Glass: a page near black, cards one step up from it, warm white text. This dark because
    /// a white desktop shows through: a grey one turns to mud.
    static let darkGlassPalette = OWPalette(
        page: 0x0B0D11, surface: 0x15181E, line: 0x564B39,
        ink: 0xF6F4F0, inkSoft: 0xC6C8CD, inkFaint: 0xA2A6AE,
        accent: 0xD6B47E, accentDeep: 0xE8CB98, onAccent: 0x17130C,
        pillFill: 0x272B33, pickerBg: 0x1E222A, pickerBorder: 0x5F5748, checkboxBorder: 0x7F7969,
        recording: 0xFF8B80, warn: 0xF7AE5A, live: 0x6FD08C)

    // Paper and Ink are one design: a flat page, near-black or warm white text on it, and lines. The
    // page, a list and a field are one colour (`surface` and `pickerBg` are `page`), so what is a
    // control is told by its edge. `pillFill` is the one other ground: a button, and the strip with the
    // window's title and the tabs. The gold and the three colours of state are those of Light Glass and
    // Dark Glass: `OWThemeChecks` had already found them readable as text on a light and a dark ground.

    /// Paper: a page a shade off white, neutral greys, champagne gold.
    static let paperPalette = OWPalette(
        page: 0xFCFCFB, surface: 0xFCFCFB, line: 0xDEDEDC,
        ink: 0x17181A, inkSoft: 0x565B62, inkFaint: 0x5F656C,
        accent: 0xC8A672, accentDeep: 0x78581F, onAccent: 0x17181A,
        pillFill: 0xEEEEED, pickerBg: 0xFCFCFB, pickerBorder: 0xC6C7C5, checkboxBorder: 0x868A90,
        recording: 0xB02A2A, warn: 0x8E4E00, live: 0x2F7D46)

    /// Ink: the same at night. Near-black, not black, and warm white text.
    static let inkPalette = OWPalette(
        page: 0x0F1114, surface: 0x0F1114, line: 0x282C33,
        ink: 0xF4F2EE, inkSoft: 0xC2C5CA, inkFaint: 0x9A9FA7,
        accent: 0xD6B47E, accentDeep: 0xE8CB98, onAccent: 0x17181A,
        pillFill: 0x181B20, pickerBg: 0x0F1114, pickerBorder: 0x3A3F48, checkboxBorder: 0x757B84,
        recording: 0xFF8B80, warn: 0xF7AE5A, live: 0x6FD08C)

    /// Open Whisperer's own identity, unchanged from 1.x.
    static let creamLight = OWPalette(
        page: 0xFAF7F1, surface: 0xFFFFFF, line: 0xDCCFB8,
        ink: 0x2A2520, inkSoft: 0x6A6157, inkFaint: 0x786F64,
        // accentDeep darkened from the historic 0x98763F: it is link text ("Grant") on the white
        // card, a button's text on its own tint, and "Speaking..." on the page, and all three
        // need WCAG AA's 4.5:1. Same gold, a shade deeper.
        accent: 0xC0A06A, accentDeep: 0x836334, onAccent: 0x2A2520,
        pillFill: 0xEADFC8, pickerBg: 0xF3EBDD, pickerBorder: 0xE0D4BD, checkboxBorder: 0xCBBFA9,
        recording: 0xCC3D33, warn: 0x8A6122, live: 0x5E8C4E, speaking: 0x548244)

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
        recording: 0xCB4242, warn: 0x8A611A, live: 0x4F8A3D, speaking: 0x4C863A)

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
        recording: 0xC04646, warn: 0x875E19, live: 0x4F8A6B, speaking: 0x478163)

    /// Authé `.champ` — the brand's champagne gold over cream. Its translucent `rgba` tokens
    /// are flattened here against the cream page, since these surfaces are opaque.
    static let champagnePalette = OWPalette(
        page: 0xFBF4EA, surface: 0xFFFFFF, line: 0xCDE6F5,
        ink: 0x162330, inkSoft: 0x465865, inkFaint: 0x627182,
        accent: 0xC29E6B, accentDeep: 0x806339, onAccent: 0x0B1017,
        pillFill: 0xEDF3F5, pickerBg: 0xF2F6F8, pickerBorder: 0xCDE6F5, checkboxBorder: 0xB8D9EC,
        recording: 0xBF4646, warn: 0x8A611A, live: 0x5E8C4E, speaking: 0x538043)

    /// Authé `.sky-champ` — sky blue leads and champagne accents, matching the source's
    /// `--primary` / `--accent` split. `accentDeep` carries the champagne (darkened from
    /// `#C29E6B` so it clears AA as link text on the white card surface); an earlier cut used a
    /// darkened sky blue there, which left the theme monochrome despite its name.
    static let skyPalette = OWPalette(
        page: 0xE7F4F9, surface: 0xFFFFFF, line: 0xC5E2F0,
        ink: 0x061D2B, inkSoft: 0x4D616B, inkFaint: 0x627078,
        accent: 0x87D1E8, accentDeep: 0x806339, onAccent: 0x061D2B,
        pillFill: 0xDCEEF6, pickerBg: 0xF0F8FB, pickerBorder: 0xC5E2F0, checkboxBorder: 0xAED6E9,
        recording: 0xBC4545, warn: 0x8A611A, live: 0x4F8A6B, speaking: 0x457F61)
}
