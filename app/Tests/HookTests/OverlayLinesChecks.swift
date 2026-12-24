import Foundation

/// The Wave overlay's line count (`overlay_lines`, set with the resize grip) must survive a
/// relaunch.
///
/// The grip was removed on 2026-07-13 and `ConfigManager.removeLegacyOverlayLines()` deleted
/// its file at every launch. The grip came back in 2.0.0 on the same file name, but the
/// cleanup stayed, so the chosen line count was lost at every relaunch until 2.1.1. The app
/// target is not unit-testable here, so its source is checked, every folder of it: the file is
/// named once (`Paths.overlayLines`), and that is used only to read it and to write it. A deletion
/// can't be searched for: the launch cleanup deletes through a list of paths. Comments are
/// stripped first.
func overlayLinesFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    let files = (FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.allObjects ?? [])
        .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    guard !files.isEmpty else {
        return ["no Swift sources found in \(sources.path)"]
    }
    var namings = 0
    let known = [#"static let overlayLines\b"#, #"contentsOf:\s*Paths\.overlayLines\b"#, #"write\(\s*to:\s*Paths\.overlayLines\b"#]
    var found = [Int](repeating: 0, count: known.count)
    for file in files {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            failures.append("\(file.lastPathComponent) could not be read")
            continue
        }
        let code = swiftCodeOnly(text)
        namings += code.components(separatedBy: "\"overlay_lines\"").count - 1
        func count(_ pattern: String) -> Int {
            try! NSRegularExpression(pattern: pattern).numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code))
        }
        let here = known.map(count)
        found = zip(found, here).map { $0 + $1 }
        if count(#"\boverlayLines\b"#) != here.reduce(0, +) {
            failures.append("\(file.lastPathComponent) uses Paths.overlayLines for something else than reading or writing it — the Wave overlay's line count must survive a relaunch, so nothing may delete it")
        }
    }
    if found != [1, 1, 1] {
        failures.append("Paths.overlayLines must be defined, read and written once each in app/Sources/OpenWhisperer, found \(found)")
    }
    if namings != 1 {
        failures.append("\"overlay_lines\" must be named exactly once in app/Sources/OpenWhisperer (Paths.overlayLines), found \(namings) — a second constant for it was how the launch cleanup kept deleting it")
    }
    return failures
}
