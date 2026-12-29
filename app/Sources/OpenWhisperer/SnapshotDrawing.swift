import AppKit

/// What the picture modes share: the sharpness and the folder of all three, and for the two that test
/// (`--render-overlay`, `--render-windows`) the pages behind and the sheet that shows one face over
/// each of them.
enum SnapshotDrawing {
    /// Pixels per point.
    static let scale: CGFloat = 2

    /// The answer a window gets from a display, given for it: `scale` pixels per point. On a Mac with no
    /// display the answer is one, and every text is drawn at half the picture's sharpness. For every
    /// window of the process, so before the first one is made: a view asks when it comes into one.
    @MainActor
    static func actAsOnADisplay() {
        let pixels: @convention(block) (NSWindow) -> CGFloat = { _ in scale }
        answer(#selector(getter: NSWindow.backingScaleFactor), pixels)
    }

    /// `block` answers `question` for every window from here on. Nothing happens when no window knows it.
    @MainActor
    static func answer(_ question: Selector, _ block: Any) {
        guard let method = class_getInstanceMethod(NSWindow.self, question) else { return }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    /// What is wrong when the window of `view` gives its views another scale than the pictures': their text
    /// is drawn blurred. No size shows it, the pixels of a file least of all. Nil when the scale is right.
    @MainActor
    static func blur(of view: NSView?) -> String? {
        let told = view?.window?.backingScaleFactor ?? 0
        return told == scale ? nil : "IS BLURRED: pixels per point \(points(told)), not \(points(scale))"
    }

    /// What is behind the face: a bright page of text, a dark one, and a busy picture.
    enum Page: CaseIterable {
        case paper, night, picture
    }

    /// A PNG with the same face over every page, side by side. `paint` draws the face into the
    /// rectangle it is given, cut to rounded corners.
    static func sheet(of size: NSSize, margin: CGFloat, cornerRadius: CGFloat, paint: (NSRect) -> Void) -> Data? {
        let tile = NSSize(width: size.width + margin * 2, height: size.height + margin * 2)
        let sheet = NSSize(width: tile.width * CGFloat(Page.allCases.count), height: tile.height)
        guard size.width > 0, size.height > 0, let rep = emptyBitmap(sheet),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        for (index, page) in Page.allCases.enumerated() {
            let origin = NSPoint(x: tile.width * CGFloat(index), y: 0)
            let tileRect = NSRect(origin: origin, size: tile)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: tileRect).addClip()
            draw(page, in: tileRect)
            let face = NSRect(x: origin.x + margin, y: margin, width: size.width, height: size.height)
            NSBezierPath(roundedRect: face, xRadius: cornerRadius, yRadius: cornerRadius).addClip()
            paint(face)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    /// What `view` draws, on nothing.
    @MainActor
    static func bitmap(of view: NSView) -> NSBitmapImageRep? { bitmap(of: view, in: view.bounds) }

    @MainActor
    private static func bitmap(of view: NSView, in rect: NSRect) -> NSBitmapImageRep? {
        guard let rep = emptyBitmap(rect.size) else { return nil }
        view.cacheDisplay(in: rect, to: rep)
        return rep
    }

    /// How far `view` draws past its own edges, in points, looked for up to 40. Content laid out too
    /// wide for its window still has a root of the window's size: it shows in no view's frame, only here.
    @MainActor
    static func overflow(of view: NSView) -> CGFloat? {
        let border: CGFloat = 40
        guard let rep = bitmap(of: view, in: view.bounds.insetBy(dx: -border, dy: -border)),
              let data = rep.bitmapData else { return nil }
        let inner = Int(border * scale), wide = rep.pixelsWide, high = rep.pixelsHigh
        var farthest = 0
        for y in 0..<high {
            let past = max(inner - y, y - (high - inner) + 1)
            let columns = past > 0 ? [0..<wide] : [0..<inner, (wide - inner)..<wide]
            for x in columns.joined() where data[y * rep.bytesPerRow + x * rep.samplesPerPixel + 3] > 5 {
                farthest = max(farthest, past, inner - x, x - (wide - inner) + 1)
            }
        }
        return CGFloat(farthest) / scale
    }

    /// Whether two drawings have the same width and the same pixels, down to `height` points from the top.
    /// Two of 255 levels are let through: the same curve can come out a level lighter or darker.
    static func isSame(_ one: NSBitmapImageRep?, _ other: NSBitmapImageRep?, fromTheTop height: CGFloat) -> Bool {
        guard let one, let other, one.pixelsWide == other.pixelsWide, one.bytesPerRow == other.bytesPerRow,
              let first = one.bitmapData, let second = other.bitmapData else { return false }
        let rows = Int(height * scale)
        guard rows > 0, rows <= one.pixelsHigh, rows <= other.pixelsHigh else { return false }
        return (0..<rows * one.bytesPerRow).allSatisfy { abs(Int(first[$0]) - Int(second[$0])) <= 2 }
    }

    static func draw(_ bitmap: NSBitmapImageRep, in rect: NSRect) {
        bitmap.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    // MARK: - The lists of sizes

    /// "440x711 pt". Sizes fall on half points, a pixel each, so a half is written and not cut off.
    static func measure(_ size: NSSize) -> String { "\(points(size.width))x\(points(size.height)) pt" }

    static func points(_ length: CGFloat) -> String {
        let tenths = (length * 10).rounded() / 10
        return tenths == tenths.rounded() ? "\(Int(tenths))" : "\(tenths)"
    }

    /// "picture 2928x1518 px": what is really in the file.
    static func pixels(of png: Data) -> String {
        let bitmap = NSBitmapImageRep(data: png)
        return "picture \(bitmap?.pixelsWide ?? 0)x\(bitmap?.pixelsHigh ?? 0) px"
    }

    /// The folder a mode writes to, made if need be. Ends the program when it cannot be made.
    static func folder(_ path: String, mode: String) -> URL {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            FileHandle.standardError.write(Data("\(mode): cannot make \(url.path): \(error.localizedDescription)\n".utf8))
            exit(1)
        }
        return url
    }

    private static func emptyBitmap(_ size: NSSize) -> NSBitmapImageRep? {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        rep?.size = size
        return rep
    }

    private static func draw(_ page: Page, in rect: NSRect) {
        switch page {
        case .paper:
            NSColor.white.setFill()
            rect.fill()
            lines(in: rect, color: NSColor(white: 0.08, alpha: 1))
        case .night:
            NSColor(white: 0.07, alpha: 1).setFill()
            rect.fill()
            lines(in: rect, color: NSColor(white: 0.92, alpha: 1))
        case .picture:
            NSGradient(colors: [
                NSColor(srgbRed: 0.95, green: 0.35, blue: 0.20, alpha: 1),
                NSColor(srgbRed: 0.98, green: 0.85, blue: 0.25, alpha: 1),
                NSColor(srgbRed: 0.15, green: 0.55, blue: 0.85, alpha: 1),
                NSColor(srgbRed: 0.10, green: 0.12, blue: 0.30, alpha: 1),
            ])?.draw(in: rect, angle: 35)
            lines(in: rect, color: NSColor(white: 1, alpha: 0.85))
        }
    }

    /// Lines of text behind the face: the hardest thing to read text over.
    private static func lines(in rect: NSRect, color: NSColor) {
        let text = "the quick brown fox jumps over the lazy dog and keeps on running through "
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: color,
        ]
        var y = rect.minY + 2
        while y < rect.maxY {
            (text + text).draw(at: NSPoint(x: rect.minX + 4, y: y), withAttributes: attributes)
            y += 18
        }
    }
}
