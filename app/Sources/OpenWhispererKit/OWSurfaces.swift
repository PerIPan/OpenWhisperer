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
/// By eye, all three, and never seen on a display: the first to tune. The wash is what shows in a
/// window's margins; less of it is more glass. Card and plate may go down only as far as the check
/// lets them, or with stronger text colours.
public struct OWSurfaces: Sendable, Equatable {
    /// The page colour over the whole window's glass. No text sits on it alone.
    public static let washOpacity = 0.30
    /// The surface colour of a card, over the wash.
    public static let cardOpacity = 0.80
    /// The page colour behind text that has no card: the window's title, the tab bar, first-run
    /// setup's header, title and footer.
    public static let plateOpacity = 0.80

    /// The windows are see-through. Never with Reduce Transparency: that is what it switches off.
    public let isGlass: Bool
    /// Opacity of a card's fill. Solid outside glass, and with Increase Contrast.
    public let card: Double
    /// Opacity of a plate's fill, same.
    public let plate: Double

    /// Nothing see-through, whatever the theme.
    public static let solid = OWSurfaces(isGlass: false, card: 1, plate: 1)

    private init(isGlass: Bool, card: Double, plate: Double) {
        self.isGlass = isGlass
        self.card = card
        self.plate = plate
    }

    public init(theme: OWTheme, reduceTransparency: Bool = false, increaseContrast: Bool = false) {
        isGlass = theme.isGlass && !reduceTransparency
        let seeThrough = isGlass && !increaseContrast
        card = seeThrough ? Self.cardOpacity : 1
        plate = seeThrough ? Self.plateOpacity : 1
    }
}
