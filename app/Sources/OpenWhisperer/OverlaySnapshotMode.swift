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
    static let screen = NSSize(width: 1440, height: 900)
    private static let margin: CGFloat = 14

    @MainActor
    static func run(folder: String) -> Never {
        registerBundledFonts()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let out = SnapshotDrawing.folder(folder, mode: "render-overlay")

        SnapshotDrawing.actAsOnADisplay()
        let overlay = TranscriptionOverlay.shared
        let theme = ThemeManager.shared.theme.rawValue
        var report = ["theme: \(theme)"]
        var failed = false
        for scene in scenes {
            // Each scene's window and views are freed before the next is made.
            autoreleasepool {
                var bare = scene
                bare.from = nil
                let sizeWithoutName = scene.from == nil ? nil : overlay.stage(bare, screen: screen)?.size
                guard let staged = overlay.stage(scene, screen: screen) else {
                    report.append("\(scene.name): no window")
                    failed = true
                    return
                }
                let size = staged.size
                var line = "\(scene.name): \(SnapshotDrawing.measure(size)), face=\(staged.drawnFace.rawValue)"
                    + (staged.hasSystemGlass ? " systemGlass" : "") + " text=\(SnapshotDrawing.points(staged.textAreaHeight)) pt"
                    + (staged.textScrolls ? " scrolls" : "")
                if let blur = SnapshotDrawing.blur(of: staged.content) {
                    line += " " + blur
                    failed = true
                }
                // The content must fill the face: the system's glass only promises to hold it.
                let content = staged.content.frame.size
                if abs(content.width - size.width) > 0.5 || abs(content.height - size.height) > 0.5 {
                    line += " CONTENT \(SnapshotDrawing.measure(content)) DOES NOT FILL THE WINDOW"
                    failed = true
                }
                // A name makes the overlay higher by its own line and by nothing else, and never wider.
                if let bare = sizeWithoutName, size != NSSize(width: bare.width, height: bare.height + OverlayMetrics.nameLine) {
                    line += " THE NAME ADDS \(SnapshotDrawing.points(size.width - bare.width)) pt OF WIDTH AND "
                        + "\(SnapshotDrawing.points(size.height - bare.height)) pt OF HEIGHT, NOT 0 AND "
                        + SnapshotDrawing.points(OverlayMetrics.nameLine)
                    failed = true
                }
                let file = out.appendingPathComponent("\(theme)-\(scene.name).png")
                if let png = picture(of: staged), (try? png.write(to: file)) != nil {
                    report.append("\(line), \(SnapshotDrawing.pixels(of: png))")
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

    private static let question = "Run the tests again and tell me what fails."

    /// As long as a name can be (`SpeakerName`): more than the smallest overlay has room for.
    private static let longName = "release-notes-for-open-whisperer"

    /// A level history shaped like a spoken phrase.
    static let speech: [Float] = (0..<50).map { i in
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
            Scene(name: "26-from-atlas", speaking: true, from: "atlas"),
            Scene(name: "27-from-32-letters", speaking: true, from: longName),
            Scene(name: "28-wide-from-and-text", width: 320, speaking: true, from: "Product owner", texts: [medium], pinned: 1),
            Scene(name: "29-hands-free-from", recorder: .listening, speaking: true, from: "atlas", mode: .handsFree,
                  levels: speech.map { $0 * 0.2 }),
            Scene(name: "30-themed-from", face: .themed, speaking: true, from: "atlas"),
            // The grip lies just above the wave: at the moment when the crest passes under it.
            Scene(name: "31-hovered-from", speaking: true, from: "atlas", hovered: true, moment: 11.83),
            // The dictation just typed stays while its answer is read aloud, right under the name.
            Scene(name: "32-from-above-a-dictation", speaking: true, from: "atlas", texts: [question], pinned: 1),
        ]
    }

    // MARK: - Drawing

    /// The overlay over the three pages, side by side.
    @MainActor
    private static func picture(of staged: TranscriptionOverlay.Staged) -> Data? {
        guard staged.size.width > 0, staged.size.height > 0,
              let content = SnapshotDrawing.bitmap(of: staged.content) else { return nil }
        // The face's shape: the glass, and the mask of the blur, cut the content to it.
        return SnapshotDrawing.sheet(of: staged.size, margin: margin, cornerRadius: OverlayMetrics.faceRadius) { face in
            if let fill = staged.fill {
                fill.setFill()
                NSBezierPath(roundedRect: face, xRadius: OverlayMetrics.faceRadius, yRadius: OverlayMetrics.faceRadius).fill()
            }
            SnapshotDrawing.draw(content, in: face)
        }
    }
}
