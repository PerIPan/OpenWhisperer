import AppKit
import OpenWhispererKit
import SwiftUI

/// `OpenWhisperer --render-overlay <folder>`: the overlay's real window in a set of states,
/// drawn into PNG files. For looking at the overlay on a Mac without a display (the build Mac
/// has none) and for comparing a change before and after.
///
/// Nothing is shown, no setting is stored, no model is loaded and the microphone is not opened.
/// The theme is the stored one (`ui_theme`): for another, run with `CFFIXED_USER_HOME` set to a
/// folder that holds it.
///
/// What a picture cannot show: the glass and the blur. The window server draws those, behind
/// the views. In their place the picture has the backdrop itself with the glass's tint over
/// it, which is harder to read on than the real, frosted glass: a mark that reads here reads
/// there. Nothing that moves is shown either, and nothing about the pointer.
enum OverlaySnapshotMode {
    /// The screen the overlay is fitted to: text scrolls past half its height.
    private static let screen = NSSize(width: 1440, height: 900)
    private static let margin: CGFloat = 14
    private static let scale: CGFloat = 2

    @MainActor
    static func run(folder: String) -> Never {
        registerBundledFonts()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let out = URL(fileURLWithPath: folder, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        } catch {
            FileHandle.standardError.write(Data("render-overlay: cannot make \(out.path): \(error.localizedDescription)\n".utf8))
            exit(1)
        }

        let overlay = TranscriptionOverlay.shared
        let theme = ThemeManager.shared.theme.rawValue
        var report = ["theme: \(theme)"]
        var failed = false
        for scene in scenes {
            // Each scene's window and views are freed before the next is made.
            autoreleasepool {
                guard let staged = overlay.stage(scene, screen: screen) else {
                    report.append("\(scene.name): no window")
                    failed = true
                    return
                }
                let size = staged.size
                var line = "\(scene.name): \(Int(size.width))x\(Int(size.height)) face=\(staged.drawnFace.rawValue)"
                    + (staged.hasSystemGlass ? " systemGlass" : "") + " text=\(Int(staged.textAreaHeight))"
                    + (staged.textScrolls ? " scrolls" : "")
                // The content must fill the face: the system's glass only promises to hold it.
                let content = staged.content.frame.size
                if abs(content.width - size.width) > 0.5 || abs(content.height - size.height) > 0.5 {
                    line += " CONTENT \(Int(content.width))x\(Int(content.height)) DOES NOT FILL THE WINDOW"
                    failed = true
                }
                let file = out.appendingPathComponent("\(theme)-\(scene.name).png")
                if let png = picture(of: staged), (try? png.write(to: file)) != nil {
                    report.append(line)
                } else {
                    report.append(line + " NOT WRITTEN")
                    failed = true
                }
            }
        }
        // The scenes' names and sizes, nothing that was said: the texts drawn are fixed samples.
        let listing = report.joined(separator: "\n") + "\n"
        try? listing.write(to: out.appendingPathComponent("\(theme)-scenes.txt"), atomically: true, encoding: .utf8)
        FileHandle.standardOutput.write(Data(listing.utf8))
        exit(failed ? 1 : 0)
    }

    // MARK: - Scenes

    private static let short = "Move the meeting to Thursday."
    private static let medium = "Good morning everyone, I think we have to move the meeting to Thursday."
    private static let long = "The overlay now shows the whole dictation: it wraps at the window's width, and the "
        + "window grows upward for it, with its bottom edge where it was. A sentence this long used to be cut "
        + "after one line, with three dots where the rest should have been."

    /// A level history shaped like a spoken phrase.
    private static let speech: [Float] = (0..<50).map { i in
        let x = Float(i)
        let envelope = 0.5 + 0.5 * sin(x * 0.21)
        let syllable = abs(sin(x * 0.9)) * 0.7 + abs(sin(x * 2.3)) * 0.3
        return min(1, max(0.02, envelope * syllable))
    }

    private static var scenes: [TranscriptionOverlay.Scene] {
        typealias Scene = TranscriptionOverlay.Scene
        return [
            Scene(name: "01-rest"),
            Scene(name: "02-recording", recorder: .recording, levels: speech),
            Scene(name: "03-transcribing", recorder: .uploading),
            Scene(name: "04-speaking", speaking: true),
            Scene(name: "05-text-just-typed", texts: [medium], newestIsFresh: true),
            Scene(name: "06-long-text", texts: [long], newestIsFresh: true),
            Scene(name: "07-three-kept", width: 220, texts: [short, medium, "Run the tests again."], pinned: 3),
            Scene(name: "08-message-problem",
                  message: "Not typed: Terminal has quit. The text is in Recent Dictations, in the menubar menu.",
                  messageIsError: true),
            Scene(name: "09-message-loading", message: "Loading speech model…"),
            Scene(name: "10-wide-recording", width: 320, recorder: .recording, levels: speech),
            Scene(name: "11-wide-speaking-text", width: 320, speaking: true, texts: [medium], pinned: 1),
            Scene(name: "12-hands-free-listening", recorder: .listening, mode: .handsFree, levels: speech.map { $0 * 0.2 }),
            Scene(name: "13-hands-free-recording", recorder: .recording, mode: .handsFree, levels: speech),
            Scene(name: "14-themed-rest", face: .themed),
            Scene(name: "15-themed-recording-text", face: .themed, width: 220, recorder: .recording,
                  texts: [medium], pinned: 1, levels: speech),
            Scene(name: "16-reduce-transparency", recorder: .recording, texts: [medium], pinned: 1,
                  levels: speech, reducesTransparency: true),
            Scene(name: "17-increase-contrast", recorder: .recording, texts: [medium], pinned: 1,
                  levels: speech, increasesContrast: true),
            Scene(name: "18-hovered-grip", texts: [medium], pinned: 1, hovered: true),
            Scene(name: "19-scrolls", width: 220,
                  texts: [Array(repeating: long, count: 9).joined(separator: " ")], newestIsFresh: true),
            Scene(name: "20-led-bars", style: .ledBars, width: 220, height: 84, recorder: .recording),
            Scene(name: "21-graph", style: .graph, width: 220, height: 84, speaking: true),
            Scene(name: "22-curtain-problem", style: .curtain, width: 220, height: 84,
                  message: "Speech model failed to load.", messageIsError: true),
            Scene(name: "23-led-bars-themed", face: .themed, style: .ledBars, width: 220, height: 84, recorder: .recording),
            Scene(name: "24-glass-before-macos-26", recorder: .recording, texts: [medium], pinned: 1,
                  levels: speech, beforeSystemGlass: true),
            Scene(name: "25-led-bars-before-macos-26", style: .ledBars, width: 220, height: 84,
                  recorder: .recording, beforeSystemGlass: true),
        ]
    }

    // MARK: - Drawing

    private enum Backdrop: CaseIterable {
        case paper, night, picture
    }

    /// The overlay over three backdrops, side by side: a bright page of text, a dark one, and
    /// a busy picture.
    @MainActor
    private static func picture(of staged: TranscriptionOverlay.Staged) -> Data? {
        let size = staged.size
        guard size.width > 0, size.height > 0, let content = bitmap(of: staged.content) else { return nil }

        let tile = NSSize(width: size.width + margin * 2, height: size.height + margin * 2)
        let sheet = NSSize(width: tile.width * CGFloat(Backdrop.allCases.count), height: tile.height)
        guard let rep = emptyBitmap(sheet), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        for (index, backdrop) in Backdrop.allCases.enumerated() {
            let origin = NSPoint(x: tile.width * CGFloat(index), y: 0)
            let tileRect = NSRect(origin: origin, size: tile)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: tileRect).addClip()
            draw(backdrop, in: tileRect)
            let face = NSRect(x: origin.x + margin, y: margin, width: size.width, height: size.height)
            // The face's shape: the glass, and the mask of the blur, cut the content to it.
            let shape = NSBezierPath(roundedRect: face, xRadius: OverlayMetrics.faceRadius, yRadius: OverlayMetrics.faceRadius)
            shape.addClip()
            if let fill = staged.fill {
                fill.setFill()
                shape.fill()
            }
            content.draw(in: face, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    private static func emptyBitmap(_ size: NSSize) -> NSBitmapImageRep? {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        rep?.size = size
        return rep
    }

    @MainActor
    private static func bitmap(of view: NSView) -> NSBitmapImageRep? {
        guard let rep = emptyBitmap(view.bounds.size) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    private static func draw(_ backdrop: Backdrop, in rect: NSRect) {
        switch backdrop {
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

    /// Lines of text behind the overlay: the hardest thing to read text over.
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
