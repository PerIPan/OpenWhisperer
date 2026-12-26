import AppKit
import CoreImage
import OpenWhispererKit
import UniformTypeIdentifiers

/// The parts of a picture of `--render-screenshots` that are not the app's own drawing: the backdrop,
/// and what the window server draws on a display, which this program cannot have (the glass's
/// blur and tint, the window's shape, its shadow and its edge).
enum ScreenshotDrawing {
    /// What is drawn on the backdrop.
    struct Face {
        let size: NSSize
        let cornerRadius: CGFloat
        /// The backdrop shows through it, blurred, under `tint`. Else the drawing covers all of it.
        let isGlass: Bool
        let tint: NSColor?
        /// The overlay switches its window's shadow off: it has only the faint one of glass.
        let hasWindowShadow: Bool
        let isLight: Bool
        /// The app's own drawing, transparent where the glass shows.
        let drawing: NSBitmapImageRep
    }

    private static let scale = SnapshotDrawing.scale
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    /// `face` in the middle of a backdrop that is `margin` points larger on each side, as a PNG.
    static func picture(of face: Face, margin: CGFloat) -> Data? {
        let size = NSSize(width: face.size.width + margin * 2, height: face.size.height + margin * 2)
        let frame = CGRect(x: margin, y: margin, width: face.size.width, height: face.size.height)
        guard let backdrop = Backdrop.image(of: size, isLight: face.isLight),
              let context = canvas(size) else { return nil }
        let bounds = CGRect(origin: .zero, size: size)
        let shape = CGPath(roundedRect: frame, cornerWidth: face.cornerRadius, cornerHeight: face.cornerRadius, transform: nil)

        context.draw(backdrop, in: bounds)
        drawShadow(of: shape, face: face, within: bounds, in: context)

        context.saveGState()
        context.addPath(shape)
        context.clip()
        if face.isGlass {
            guard let frosted = blurred(backdrop, by: glassBlur) else { return nil }
            context.draw(frosted, in: bounds)
            context.setFillColor(face.tint?.cgColor ?? .clear)
            context.fill(frame)
        }
        let drawing = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = drawing
        SnapshotDrawing.draw(face.drawing, in: frame)
        NSGraphicsContext.restoreGraphicsState()
        context.restoreGState()

        drawEdge(around: frame, face: face, in: context)
        guard let picture = context.makeImage(), let result = canvas(size, bits: 8) else { return nil }
        result.draw(picture, in: bounds)
        return result.makeImage().flatMap(png)
    }

    // MARK: - What the window server draws

    /// By eye: how far the glass spreads what is behind it, in points.
    private static let glassBlur: CGFloat = 26

    /// By eye, near the shadow macOS gives the active window: a wide one that falls, and a close
    /// one that ties the window to what is behind it. Outside the window only: it does not
    /// darken the glass.
    private static func drawShadow(of shape: CGPath, face: Face, within bounds: CGRect, in context: CGContext) {
        let shadows: [(drop: CGFloat, blur: CGFloat, opacity: CGFloat)] = face.hasWindowShadow
            ? [(14, 34, face.isLight ? 0.34 : 0.55), (1, 5, face.isLight ? 0.16 : 0.30)]
            : [(3, 14, face.isLight ? 0.16 : 0.34)]
        for shadow in shadows {
            context.saveGState()
            context.addRect(bounds)
            context.addPath(shape)
            context.clip(using: .evenOdd)
            // A shadow's measures ignore the context's scale.
            context.setShadow(offset: CGSize(width: 0, height: -shadow.drop * scale), blur: shadow.blur * scale,
                              color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shadow.opacity))
            context.addPath(shape)
            context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
            context.fillPath()
            context.restoreGState()
        }
    }

    /// The fine edge: a dark line outside and a light one inside, each a pixel wide.
    private static func drawEdge(around frame: CGRect, face: Face, in context: CGContext) {
        let line = 1 / scale
        let lines: [(outset: CGFloat, white: CGFloat, opacity: CGFloat)] = face.isLight
            ? [(line / 2, 0, 0.14), (-line / 2, 1, 0.55)]
            : [(line / 2, 0, 0.60), (-line / 2, 1, 0.20)]
        for edge in lines {
            let rect = frame.insetBy(dx: -edge.outset, dy: -edge.outset)
            let radius = face.cornerRadius + edge.outset
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.setStrokeColor(CGColor(srgbRed: edge.white, green: edge.white, blue: edge.white, alpha: edge.opacity))
            context.setLineWidth(line)
            context.strokePath()
        }
    }

    // MARK: - The backdrop

    /// A calm blend of three colours, such as a desktop could have: wide swells with soft edges. No
    /// text, no picture, nothing of anyone's. It is worked out here, so it is the same every time.
    private enum Backdrop {
        /// The ground from the top to the bottom, the far swell and the near one from the left to the right.
        private struct Colors {
            let ground: [UInt32]
            let far: [UInt32]
            let near: [UInt32]
        }

        private static let day = Colors(ground: [0x86AEE2, 0xB9C3EA, 0xF3CDB4], far: [0xACABE2, 0xE8BBC0],
                                        near: [0xF2C4A0, 0xF7DEC2])
        private static let night = Colors(ground: [0x1B3C7C, 0x283584, 0x573C86], far: [0x3A3A98, 0x7E468E],
                                          near: [0x8C4A78, 0xC4786C])

        static func image(of size: NSSize, isLight: Bool) -> CGImage? {
            guard let context = canvas(size) else { return nil }
            let colors = isLight ? day : night
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
            func fill(_ hexes: [UInt32], from start: CGPoint, to end: CGPoint) {
                let gradient = CGGradient(colorsSpace: colorSpace, colors: hexes.map(color) as CFArray, locations: nil)
                guard let gradient else { return }
                context.drawLinearGradient(gradient, start: start, end: end,
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            /// From the left edge to the right one, over everything below it.
            func swell(_ start: CGPoint, _ first: CGPoint, _ second: CGPoint, _ end: CGPoint, _ hexes: [UInt32]) {
                context.saveGState()
                context.move(to: start)
                context.addCurve(to: end, control1: first, control2: second)
                context.addLine(to: at(1.1, -0.1))
                context.addLine(to: at(-0.1, -0.1))
                context.closePath()
                context.clip()
                fill(hexes, from: at(0, 0.4), to: at(1, 0.2))
                context.restoreGState()
            }
            fill(colors.ground, from: at(0.15, 1), to: at(0.85, 0))
            swell(at(-0.1, 0.50), at(0.30, 0.86), at(0.62, 0.30), at(1.1, 0.70), colors.far)
            swell(at(-0.1, 0.34), at(0.36, 0.08), at(0.62, 0.52), at(1.1, 0.30), colors.near)
            return context.makeImage().flatMap { blurred($0, by: 0.045 * min(size.width, size.height)) }
        }
    }

    // MARK: - Tools

    private static func color(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// A bitmap of `size` points, measured in points, without transparency. 16 bits by default: a
    /// gradient this soft shows stripes when it is rounded to 8 more than once.
    private static func canvas(_ size: NSSize, bits: Int = 16) -> CGContext? {
        let order = bits == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0
        let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                bitsPerComponent: bits, bytesPerRow: 0, space: colorSpace,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | order)
        context?.scaleBy(x: scale, y: scale)
        return context
    }

    /// A Gaussian blur of `radius` points. The edge pixels go on outside, so that the rim does not fade.
    private static func blurred(_ image: CGImage, by radius: CGFloat) -> CGImage? {
        let source = CIImage(cgImage: image)
        return CIContext(options: [.outputColorSpace: colorSpace])
            .createCGImage(source.clampedToExtent().applyingGaussianBlur(sigma: radius * scale), from: source.extent,
                           format: .RGBA16, colorSpace: colorSpace)
    }

    /// Two pixels per point, and said to be sRGB.
    private static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        let density = 72 * scale
        CGImageDestinationAddImage(file, image, [kCGImagePropertyDPIWidth: density, kCGImagePropertyDPIHeight: density] as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
