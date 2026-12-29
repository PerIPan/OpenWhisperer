import AppKit
import OpenWhispererKit

/// The one place that makes the app's glass, for the overlay (`TranscriptionOverlay`) and for the
/// windows (`OWBackdropView`), so that both look alike and are tuned together: the system's own
/// glass on macOS 26 and later, a blur of what is behind the window before.
///
/// Its colours are resolved when they are set, in the appearance given. Whoever holds the glass
/// calls `repaint` when the theme or that appearance changes, and hears of it from outside the
/// glass: from the window, or from a view the glass is in, never from the content.
///
/// **What stands in the glass has the look of its window.** The system's glass gives the view it
/// keeps its content in an appearance of its own, and by default it may choose light or dark by what
/// is behind the window (its debug text, read on macOS 27.2: `adaptiveAppearance=on`). The tint and the window's title
/// are not in there and would stay as they are: in Auto Glass on a light Mac, over a dark window, a
/// black title on a near-black plate. AppKit has no public switch for it (headers of 26.5 and 27.2).
/// So the content stands in a view with the window's appearance, which wins over the glass's. That
/// the glass does switch behind a view this large was not seen: the build Mac has no display.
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

    /// The system's glass with `content` filling it. Nil before macOS 26. `appearance` is the one of
    /// the window it goes into.
    static func system(holding content: NSView, cornerRadius: CGFloat, in appearance: NSAppearance) -> NSView? {
        guard #available(macOS 26.0, *) else { return nil }
        let glass = NSGlassEffectView()
        glass.style = .regular   // not .clear: without frost, text behind competes with ours
        glass.cornerRadius = cornerRadius
        // The window's look is given to this view (`repaint`), not to `content`: taken out of the
        // glass, for a solid theme, `content` follows its window again by itself.
        let holder = NSView()
        holder.addSubview(content)
        pin(content, to: holder)
        glass.contentView = holder
        // The header promises the content sits inside the glass, not that it fills it.
        if holder.isDescendant(of: glass) { pin(holder, to: glass) }
        repaint(glass, in: appearance)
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

    /// Set the look of a glass made here, its colours and the appearance of what stands in it: at the
    /// start, and again when the theme or the window's appearance changed. Both in this one place, so
    /// that they are never of two looks.
    static func repaint(_ view: NSView, in appearance: NSAppearance) {
        if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
            glass.tintColor = tint(in: appearance)
            glass.contentView?.appearance = appearance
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
