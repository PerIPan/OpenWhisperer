import Foundation

/// How the surfaces of the app's windows are drawn: from the theme, and from two of the Mac's
/// display options (System Settings, Accessibility, Display).
///
/// In a glass theme a window is, from the back to the front: the system's glass, a wash of the
/// theme's page colour over all of it, and on that the plates and cards that text stands on. The
/// opacities are ours, so what is readable can be computed: how the system weighs the tint of its
/// own glass is not documented. `OWThemeChecks` holds every text at 4.5:1 on wash and card together,
/// over a black and over a white desktop, as if the glass did not blur at all.
///
/// Light and dark each have their own. A dark sheet over a white desktop turns to grey mud long
/// before a white sheet over a black one does, so Dark Glass is washed more strongly.
///
/// By eye, all six, from pictures without the system's blur. The owner used the windows of 2.2.1 on a
/// display, with washes of 0.46 and 0.58, and asked for "slightly more see-through" (28 Dec 2026):
/// each went down by 0.10, and has not been seen on a display since. **The two washes are the first
/// to tune:** they are what shows in a window's margins, and less is more glass. The light one has
/// one more such step: at 0.26 `OWThemeChecks` still passes, at 0.24 it does not.
///
/// Card and plate are the overlay's own two values (`OverlayFace.textPlateOpacity` and
/// `casingOpacity`), which the owner has seen and liked. At 0.80, over a wash of 0.30, sharp text
/// behind the window could be read through the small text on a card.
public struct OWSurfaces: Sendable, Equatable {
    /// One appearance's opacities.
    public struct Opacity: Sendable, Equatable {
        /// The page colour over the whole window's glass. No text sits on it alone.
        public let wash: Double
        /// The surface colour of a card, over the wash.
        public let card: Double
        /// The page colour behind text that has no card: the window's title, the tab bar, first-run
        /// setup's header, title and footer.
        public let plate: Double

        public init(wash: Double, card: Double, plate: Double) {
            self.wash = wash
            self.card = card
            self.plate = plate
        }

        fileprivate static let solid = Opacity(wash: 1, card: 1, plate: 1)
        fileprivate var withSolidCards: Opacity { Opacity(wash: wash, card: 1, plate: 1) }
    }

    /// Light Glass, and Auto Glass on a light Mac.
    public static let lightGlass = Opacity(wash: 0.36, card: 0.90, plate: 0.86)
    /// Dark Glass, and Auto Glass on a dark Mac.
    public static let darkGlass = Opacity(wash: 0.48, card: 0.90, plate: 0.86)

    /// The windows are see-through. Never with Reduce Transparency: that is what it switches off.
    public let isGlass: Bool
    /// What is drawn in a light window and in a dark one. All solid outside glass; with Increase
    /// Contrast the cards and plates are.
    public let light: Opacity
    public let dark: Opacity

    /// Nothing see-through, whatever the theme.
    public static let solid = OWSurfaces(isGlass: false, light: .solid, dark: .solid)

    /// Something behind a card shows through it.
    public var hasSeeThroughCards: Bool { light.card < 1 || dark.card < 1 }

    private init(isGlass: Bool, light: Opacity, dark: Opacity) {
        self.isGlass = isGlass
        self.light = light
        self.dark = dark
    }

    public init(theme: OWTheme, reduceTransparency: Bool = false, increaseContrast: Bool = false) {
        guard theme.isGlass, !reduceTransparency else {
            self = .solid
            return
        }
        self.init(isGlass: true,
                  light: increaseContrast ? Self.lightGlass.withSolidCards : Self.lightGlass,
                  dark: increaseContrast ? Self.darkGlass.withSolidCards : Self.darkGlass)
    }
}
