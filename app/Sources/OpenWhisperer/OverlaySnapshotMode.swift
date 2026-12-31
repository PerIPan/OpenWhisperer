import AppKit
import OpenWhispererKit
import SwiftUI

/// `OpenWhisperer --render-overlay <folder>`: the overlay's real window in a set of states,
/// drawn into PNG files. For looking at the overlay on a Mac without a display (the build Mac
/// has none) and for comparing a change before and after.
///
/// Nothing is shown, no setting is stored, no model is loaded and the microphone is not opened.
/// The theme is the stored one (`ui_theme`): for another, run with `CFFIXED_USER_HOME` set to a
/// folder that holds it. A theme that follows the Mac, as the default does, is drawn twice, light and
/// dark, whatever this Mac is set to.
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
        if let missing = OWFont.missingNote {
            FileHandle.standardError.write(Data("render-overlay: \(missing)\n".utf8))
            exit(1)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let out = SnapshotDrawing.folder(folder, mode: "render-overlay")

        SnapshotDrawing.actAsOnADisplay()
        let overlay = TranscriptionOverlay.shared
        let theme = ThemeManager.shared.theme
        var report = ["theme: \(theme.rawValue)"]
        var failed = false
        for form in WindowSnapshotMode.forms(of: theme) {
            // The overlay asks the app, as it asks the Mac when it runs. No menubar icon here.
            app.appearance = form.appearance
            for scene in scenes {
                // Each scene's window and views are freed before the next is made.
                autoreleasepool {
                    let name = "\(form.name)-\(scene.name)"
                    @MainActor func drawn(from name: String?) -> (size: NSSize, drawing: NSBitmapImageRep?)? {
                        var other = scene
                        other.from = name
                        return overlay.stage(other, screen: screen).map { ($0.size, SnapshotDrawing.bitmap(of: $0.content)) }
                    }
                    let without = scene.from == nil ? nil : drawn(from: nil)
                    let renamed = scene.from == nil || scene.hidesName ? nil : drawn(from: "someone else")
                    guard let staged = overlay.stage(scene, screen: screen) else {
                        report.append("\(name): no window")
                        failed = true
                        return
                    }
                    let size = staged.size
                    var line = "\(name): \(SnapshotDrawing.measure(size)), face=\(staged.drawnFace.rawValue)"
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
                    // A name makes the overlay higher by its own line and by nothing else, and never wider. What
                    // stands above the line is as it was. Where no name may show, the picture is the same one.
                    if let without {
                        let more = scene.hidesName ? 0 : OverlayMetrics.nameLine
                        if size != NSSize(width: without.size.width, height: without.size.height + more) {
                            line += " THE NAME ADDS \(SnapshotDrawing.points(size.width - without.size.width)) pt OF WIDTH AND "
                                + "\(SnapshotDrawing.points(size.height - without.size.height)) pt OF HEIGHT, NOT 0 AND "
                                + SnapshotDrawing.points(more)
                            failed = true
                        }
                        // The wave, or the bars down to where the rounded corners begin: those go with the height.
                        let above = scene.style == .wave ? OverlayMetrics.edge + OverlayMetrics.waveHeight
                            : without.size.height - OverlayMetrics.faceRadius * 2
                        if !SnapshotDrawing.isSame(without.drawing, SnapshotDrawing.bitmap(of: staged.content),
                                                   fromTheTop: scene.hidesName ? size.height : above) {
                            line += scene.hidesName ? " A NAME CHANGES THE PICTURE" : " THE NAME CHANGES WHAT STANDS ABOVE IT"
                            failed = true
                        }
                    }
                    // The line can take its place and show nothing: another name gives another picture.
                    if let renamed, SnapshotDrawing.isSame(renamed.drawing, SnapshotDrawing.bitmap(of: staged.content),
                                                           fromTheTop: size.height) {
                        line += " THE NAME IS NOT DRAWN"
                        failed = true
                    }
                    let file = out.appendingPathComponent("\(name).png")
                    if let png = picture(of: staged), (try? png.write(to: file)) != nil {
                        report.append("\(line), \(SnapshotDrawing.pixels(of: png))")
                    } else {
                        report.append(line + " NOT WRITTEN")
                        failed = true
                    }
                }
            }
        }
        // The scenes' names and sizes, nothing that was said: the texts drawn are fixed samples.
        let listing = report.joined(separator: "\n") + "\n"
        try? listing.write(to: out.appendingPathComponent("\(theme.rawValue)-scenes.txt"), atomically: true, encoding: .utf8)
        FileHandle.standardOutput.write(Data(listing.utf8))
        exit(failed ? 1 : 0)
    }

    // MARK: - Scenes

    private static let short = "Move the meeting to Thursday."
    private static let medium = "Good morning everyone, I think we have to move the meeting to Thursday."
    private static let long = "The overlay now shows the whole dictation: it wraps at the window's width, and the "
        + "window grows upward for it, with its bottom edge where it was. A sentence this long used to be cut "
        + "after one line, with three dots where the rest should have been."

    private static let question = "Merge main->dev, run the tests and tell me what fails."

    /// As long as a name can be (`SpeakerName`): more than the smallest overlay has room for.
    private static let longName = "release-notes-for-open-whisperer"

    /// A level history shaped like a spoken phrase.
    static let speech: [Float] = (0..<50).map { i in
        let x = Float(i)
        let envelope = 0.5 + 0.5 * sin(x * 0.21)
        let syllable = abs(sin(x * 0.9)) * 0.7 + abs(sin(x * 2.3)) * 0.3
        return min(1, max(0.02, envelope * syllable))
    }

    /// The bands of a spoken vowel, for LED Bars, Graph and Curtain: high at the left, with three swells.
    private static let sound: [Float] = (0..<SpectrumBands.bandCount).map { i in
        let x = Float(i) / Float(SpectrumBands.bandCount - 1)
        let swells = [(0.12, 0.09, 0.95), (0.40, 0.10, 0.70), (0.72, 0.12, 0.42)] as [(Float, Float, Float)]
        let level = swells.reduce(Float(0.08)) { $0 + $1.2 * exp(-pow((x - $1.0) / $1.1, 2)) }
        return min(1, level * (0.86 + 0.14 * sin(Float(i) * 1.7)))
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
            Scene(name: "08-message-problem", message: DeliveryRefusal.targetQuit.status(), messageIsError: true),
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
            Scene(name: "20-led-bars", style: .ledBars, width: 220, height: 84, recorder: .recording, bands: sound),
            Scene(name: "21-graph", style: .graph, width: 220, height: 84, speaking: true, bands: sound),
            Scene(name: "22-curtain-problem", style: .curtain, width: 220, height: 84,
                  message: "Speech model failed to load.", messageIsError: true),
            Scene(name: "23-led-bars-themed", face: .themed, style: .ledBars, width: 220, height: 84, recorder: .recording,
                  bands: sound),
            Scene(name: "24-glass-before-macos-26", recorder: .recording, texts: [medium], pinned: 1,
                  levels: speech, beforeSystemGlass: true),
            Scene(name: "25-led-bars-before-macos-26", style: .ledBars, width: 220, height: 84,
                  recorder: .recording, bands: sound, beforeSystemGlass: true),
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
            // LED Bars says it too, under the bars.
            Scene(name: "33-led-bars-speaking", style: .ledBars, width: 220, height: 84, speaking: true, bands: sound),
            Scene(name: "34-led-bars-from", style: .ledBars, width: 220, height: 84, speaking: true, from: "atlas", bands: sound),
            Scene(name: "35-led-bars-themed-from", face: .themed, style: .ledBars, width: 220, height: 84, speaking: true,
                  from: "atlas", bands: sound),
            Scene(name: "36-led-bars-from-before-macos-26", style: .ledBars, width: 220, height: 84, speaking: true,
                  from: "atlas", bands: sound, beforeSystemGlass: true),
            Scene(name: "37-led-bars-from-32-letters", style: .ledBars, speaking: true, from: longName, bands: sound),
            Scene(name: "38-led-bars-from-solid", style: .ledBars, speaking: true, from: "atlas", bands: sound,
                  reducesTransparency: true),
            // A name that must not show: in the two other styles, during a recording, beside a problem.
            Scene(name: "39-graph-hides-from", style: .graph, width: 220, height: 84, speaking: true, from: "atlas",
                  hidesName: true, bands: sound),
            Scene(name: "40-curtain-hides-from", style: .curtain, width: 220, height: 84, speaking: true, from: "atlas",
                  hidesName: true, bands: sound),
            Scene(name: "41-led-bars-recording-hides-from", style: .ledBars, width: 220, height: 84, recorder: .recording,
                  speaking: true, from: "atlas", hidesName: true, bands: sound),
            Scene(name: "42-led-bars-problem-hides-from", style: .ledBars, width: 220, height: 84, speaking: true,
                  from: "atlas", hidesName: true, message: "Speech model failed to load.", messageIsError: true),
            // Ctrl+C with Ctrl as the key, while a text is read: a recording for a moment. The name stays.
            Scene(name: "43-shortcut-keeps-from", recorder: .recording, recordingFor: 0.1, speaking: true, from: "atlas",
                  levels: speech),
            // The pause that ends a Hands-Free recording, two thirds over.
            Scene(name: "44-hands-free-pause", recorder: .recording, mode: .handsFree, levels: speech, pause: 0.66),
            Scene(name: "45-themed-hands-free-pause", face: .themed, recorder: .recording, mode: .handsFree, levels: speech,
                  pause: 0.66),
            Scene(name: "46-led-bars-hands-free-pause", style: .ledBars, width: 220, height: 84, recorder: .recording,
                  mode: .handsFree, bands: sound, pause: 0.66),
            // The longest word a badge has, at the smallest width that shows it.
            Scene(name: "47-wide-transcribing", width: 280, recorder: .uploading),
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
