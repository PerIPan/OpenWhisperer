import Foundation

/// The Wave overlay's line count (`overlay_lines`, set with the resize grip) must survive a
/// relaunch.
///
/// The grip was removed on 2026-07-13 and `ConfigManager.removeLegacyOverlayLines()` deleted
/// its file at every launch. The grip came back in 2.0.0 on the same file name, but the
/// cleanup stayed, so the chosen line count was lost at every relaunch until 2.1.1. The app
/// target is not unit-testable here, so its source is checked: the file is named once
/// (`Paths.overlayLines`), and nothing deletes it. Comments are stripped first.
func overlayLinesFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    guard let files = try? FileManager.default.contentsOfDirectory(
        at: sources, includingPropertiesForKeys: nil) else {
        return ["app/Sources/OpenWhisperer could not be listed at \(sources.path)"]
    }
    var namings = 0
    for file in files where file.pathExtension == "swift" {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            failures.append("\(file.lastPathComponent) could not be read")
            continue
        }
        let code = swiftCodeOnly(text)
        namings += code.components(separatedBy: "\"overlay_lines\"").count - 1
        if code.range(of: #"removeItem\(\s*at:\s*Paths\.overlayLines"#,
                      options: .regularExpression) != nil {
            failures.append("\(file.lastPathComponent) deletes Paths.overlayLines — the Wave overlay's line count must survive a relaunch")
        }
    }
    if namings != 1 {
        failures.append("\"overlay_lines\" must be named exactly once in app/Sources/OpenWhisperer (Paths.overlayLines), found \(namings) — a second constant for it was how the launch cleanup kept deleting it")
    }
    return failures
}
