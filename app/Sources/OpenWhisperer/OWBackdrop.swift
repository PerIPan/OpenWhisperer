import AppKit
import OpenWhispererKit
import SwiftUI

extension View {
    /// The ground every titled window of the app stands on: put on the root view that goes into
    /// the window, before `ThemeManager.style`. Glass in a glass theme, otherwise the page colour.
    /// `HookTests` fails for a file that makes a titled window without it.
    func owWindowBackdrop() -> some View { modifier(OWWindowBackdrop()) }

    /// On glass, a card behind text that has none in the solid themes. It is `inset` points
    /// smaller than the view on each side and takes no room of its own, so the text sits in the
    /// same place in every theme.
    func owGlassCard(inset: CGFloat) -> some View {
        background {
            if ThemeManager.surfaces.isGlass {
                OWCardFace().padding(inset)
            } else if ThemeManager.drawsLines {
                OWCardFace().offset(y: 1)   // the line under the titlebar's strip
            }
        }
    }

    /// A strip of the window that holds text and is no card: the tab bar, first-run setup's header
    /// and footer. A plate on glass, the page colour otherwise. It stops at the titlebar, which
    /// has the backdrop's own plate: one on the other would show as a darker band.
    func owPlate() -> some View {
        background(OWColor.plate, ignoresSafeAreaEdges: [])
    }

    /// The strip right under the titlebar, the tabs and setup's steps. In a theme of lines it goes on
    /// from the titlebar in one colour; elsewhere it is a plate like the others.
    func owTopStrip() -> some View {
        background(ThemeManager.drawsLines ? OWColor.pillFill : OWColor.plate, ignoresSafeAreaEdges: [])
    }
}

/// What a card is drawn with, in every window.
///
/// In a glass theme its line is champagne, and lit from above: full at the top, softer at the
/// bottom, as light runs along the rim of a glass. It is what tells a white card from a white
/// desktop. No shadow under a see-through fill: it would show through and grey the card.
///
/// In a theme of lines a card is a section of the page: no fill, no edge, and one line across the window
/// above it. The line stands one point higher than the section, so that the first one falls on the line
/// under the tabs and is not a second line beside it. There is none under the last section.
struct OWCardFace: View {
    var body: some View {
        if ThemeManager.drawsLines {
            OWColor.line.frame(height: 1).frame(maxHeight: .infinity, alignment: .top).offset(y: -1)
        } else {
            card
        }
    }

    @ViewBuilder
    private var card: some View {
        let glass = ThemeManager.isGlassTheme
        let shape = RoundedRectangle(cornerRadius: glass ? 14 : 12, style: .continuous)
        shape
            .fill(OWColor.card)
            .shadow(color: Color(red: 0.18, green: 0.14, blue: 0.08)
                .opacity(ThemeManager.surfaces.hasSeeThroughCards ? 0 : 0.08), radius: 5, x: 0, y: 2)
            .overlay {
                if glass {
                    shape.strokeBorder(LinearGradient(colors: [OWColor.line, OWColor.line.opacity(0.6)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1)
                } else {
                    shape.strokeBorder(OWColor.line, lineWidth: 0.6)
                }
            }
    }
}

private struct OWWindowBackdrop: ViewModifier {
    func body(content: Content) -> some View {
        WholePoints { content }
            // For every label that sets no colour: the system's own is black or white by the
            // window's appearance, and no contrast check covers it.
            .foregroundColor(OWColor.ink)
            .background(Backdrop().ignoresSafeArea().accessibilityHidden(true))
    }

    /// The content, as wide and as high as a whole number of points, from the top down. A window
    /// has no other size, and one that is half a point larger than its content centres it: with that
    /// half point above the content the backdrop no longer touches the titlebar, and ends under it.
    private struct WholePoints: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let size = subviews.first?.sizeThatFits(proposal) ?? .zero
            func whole(_ length: CGFloat) -> CGFloat { (length - 0.01).rounded(.up) }   // 28.000001 is 28
            return CGSize(width: whole(size.width), height: whole(size.height))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: proposal)
        }
    }

    private struct Backdrop: NSViewRepresentable {
        func makeNSView(context: Context) -> OWBackdropView { OWBackdropView() }
        func updateNSView(_ view: OWBackdropView, context: Context) {}   // painted by ThemeManager
    }
}

/// The back of a window, titlebar included. In a glass theme, from the back to the front: the glass
/// (`OWGlass`), a wash of the page colour over all of it, and a plate under the window's title. In
/// a solid one: the page colour.
///
/// `ThemeManager` says which, and makes the window see-through only while this view draws glass
/// in it. The wash is what keeps the window a window: with something drawn at every point, its
/// titlebar too, it has an edge, a shadow, and a titlebar that takes the press that moves it.
final class OWBackdropView: NSView {
    private let fills = OWBackdropFills()
    private var glass: NSView?
    /// The window it was in last. Weak, so that a window going away reads as none.
    private weak var home: NSWindow?

    override init(frame: NSRect) {
        super.init(frame: frame)
        paint(.solid)   // until ThemeManager says otherwise
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("made in code only") }

    /// Draw what `surfaces` asks for, in the palette in force.
    func paint(_ surfaces: OWSurfaces) {
        if surfaces.isGlass != (glass != nil) || fills.superview == nil {
            glass?.removeFromSuperview()
            fills.removeFromSuperview()
            glass = surfaces.isGlass ? makeGlass() : nil
            place(glass ?? fills)
        }
        fills.paint(surfaces)
        repaintGlass()
    }

    private func place(_ back: NSView) {
        addSubview(back)
        OWGlass.pin(back, to: self)
    }

    /// For a picture (`--render-windows`): take the glass away and leave the wash and the title's
    /// plate as they are. Off screen the system's glass draws an opaque fill in its own place.
    func dropGlass() {
        guard let glass else { return }
        glass.removeFromSuperview()
        fills.removeFromSuperview()
        self.glass = nil
        place(fills)
    }

    /// The fills go inside the glass, not beside it: only its content has a promised place in front.
    private func makeGlass() -> NSView {
        // No corner radius: the window cuts its content to its own shape, and does not tell it.
        if OWGlass.windowsUseSystemGlass,
           let glass = OWGlass.system(holding: fills, cornerRadius: 0, in: effectiveAppearance) {
            return glass
        }
        return OWGlass.blur(OWGlass.standInMaterial(in: effectiveAppearance), holding: [fills])
    }

    private func repaintGlass() {
        if let glass { OWGlass.repaint(glass, in: effectiveAppearance) }
    }

    // This view stands outside the glass, so it always hears of a change. The fills inside have the
    // look they are given (`OWGlass.repaint`) and are drawn again by themselves once they have it.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        repaintGlass()   // Auto Glass
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        ThemeManager.backdropMoved(self, from: home === window ? nil : home)
        home = window
    }

    // MARK: - Moving the window

    // The titlebar lets a press through to what is under it, and the window moves only if that
    // view allows it. The glass and the fills are never asked: this view answers for them.
    override var mouseDownCanMoveWindow: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
}

/// The wash over the whole window, or the page colour, and the plate under the window's title.
private final class OWBackdropFills: NSView {
    private let ground = OWFillView()
    private let titlePlate = OWFillView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(ground)
        addSubview(titlePlate)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("made in code only") }

    func paint(_ surfaces: OWSurfaces) {
        let palettes = ThemeManager.activePalettes
        ground.color = .ow(palettes.light.page, palettes.dark.page,
                           opacity: (surfaces.light.wash, surfaces.dark.wash))
        // In a theme of lines the title stands on the strip that goes on under the tabs (`owTopStrip`).
        let lines = ThemeManager.drawsLines
        let strip: KeyPath<OWPalette, UInt32> = lines ? \.pillFill : \.page
        titlePlate.color = .ow(palettes.light[keyPath: strip], palettes.dark[keyPath: strip],
                               opacity: (surfaces.light.plate, surfaces.dark.plate))
        titlePlate.isHidden = !surfaces.isGlass && !lines
        needsLayout = true
    }

    override func layout() {
        super.layout()
        ground.frame = bounds
        // The titlebar's height: what the window keeps free of content at the top.
        let titlebar = window.map { max(0, bounds.maxY - convert($0.contentLayoutRect, from: nil).maxY) } ?? 0
        titlePlate.frame = NSRect(x: 0, y: bounds.maxY - titlebar, width: bounds.width, height: titlebar)
    }
}

/// One colour over its whole area. Drawn again by AppKit when the appearance changes, so a colour
/// with a light and a dark value follows it.
private final class OWFillView: NSView {
    var color: NSColor = .clear {
        didSet { needsDisplay = true }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("made in code only") }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = color.cgColor }
}
