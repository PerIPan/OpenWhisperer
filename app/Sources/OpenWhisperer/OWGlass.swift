import AppKit
import OpenWhispererKit

/// The one place that makes the app's glass, for the overlay (`TranscriptionOverlay`) and for the
/// windows (`OWBackdropView`), so that both look alike and are tuned together: the system's own
/// glass on macOS 26 and later, a blur of what is behind the window before.
///
/// Its colours are resolved when they are set, in the appearance given. Whoever holds the glass
/// calls `repaint` when the theme or that appearance changes.
enum OWGlass {
    /// THE SWITCH FOR THE WINDOWS. True: the system's glass, as the overlay has it. False: the
    /// blur, on every macOS. Apple keeps its glass for controls and names blurs for whole windows.
    /// The owner used 2.2.1's windows on a display and called them great (28 Dec 2026); which of the
    /// two his Mac drew was not asked. The overlay does not read this.
    static let windowsUseSystemGlass = true

    /// By eye: the tint of the system's glass, the theme's page colour. Too clear: +0.10; too
    /// milky: −0.10.
    static let tintLight: CGFloat = 0.20
    static let tintDark: CGFloat = 0.35

    /// The system's glass with `content` filling it. Nil before macOS 26.
    static func system(holding content: NSView, cornerRadius: CGFloat, in appearance: NSAppearance) -> NSView? {
        guard #available(macOS 26.0, *) else { return nil }
        let glass = NSGlassEffectView()
        glass.style = .regular   // not .clear: without frost, text behind competes with ours
        glass.cornerRadius = cornerRadius
        glass.tintColor = tint(in: appearance)
        glass.contentView = content
        // The header promises the content sits inside the glass, not that it fills it.
        if content.isDescendant(of: glass) { pin(content, to: glass) }
        return glass
    }

    /// A blur of whatever is behind the window, with `layers` filling it, the last one in front.
    /// To give it a shape, use `maskImage`: touching its own layer (cornerRadius, masksToBounds)
    /// silently breaks the blur.
    static func blur(_ material: NSVisualEffectView.Material, holding layers: [NSView]) -> NSVisualEffectView {
        let effect = NSVisualEffectView()
        effect.blendingMode = .behindWindow
        effect.state = .active   // the default fades it whenever the window is not the active one
        effect.material = material
        for view in layers {
            effect.addSubview(view)
            pin(view, to: effect)
        }
        return effect
    }

    /// Set the colours of a glass made here again: the theme or the appearance changed.
    static func repaint(_ view: NSView, in appearance: NSAppearance) {
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
            glass.tintColor = tint(in: appearance)
        } else if let effect = view as? NSVisualEffectView {
            effect.material = standInMaterial(in: appearance)
        }
    }

    /// The page colour of the theme in force, in this appearance.
    static func page(in appearance: NSAppearance) -> UInt32 {
        let palettes = ThemeManager.activePalettes
        return isDark(appearance) ? palettes.dark.page : palettes.light.page
    }

    /// Whether a window with this appearance is a dark one.
    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    /// The glass's tint. For looks only: how the system weighs a tint's alpha is not documented,
    /// so everything that has to be read sits on its own plate or card.
    static func tint(in appearance: NSAppearance) -> NSColor {
        let page = page(in: appearance)
        return NSColor.ow(page, page).withAlphaComponent(isLight(page) ? tintLight : tintDark)
    }

    /// The blur that stands in for the glass. It has no tint.
    static func standInMaterial(in appearance: NSAppearance) -> NSVisualEffectView.Material {
        isLight(page(in: appearance)) ? .popover : .hudWindow
    }

    /// Whether a 0xRRGGBB page colour is a light one, by its relative luminance.
    static func isLight(_ hex: UInt32) -> Bool {
        func channel(_ raw: UInt32) -> Double {
            let c = Double(raw) / 255.0
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel((hex >> 16) & 0xFF)
            + 0.7152 * channel((hex >> 8) & 0xFF)
            + 0.0722 * channel(hex & 0xFF) > 0.55
    }

    static func pin(_ view: NSView, to other: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: other.topAnchor),
            view.bottomAnchor.constraint(equalTo: other.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: other.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: other.trailingAnchor),
        ])
    }
}
