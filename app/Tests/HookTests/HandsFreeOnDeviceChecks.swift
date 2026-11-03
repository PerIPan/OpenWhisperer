import Foundation
import OpenWhispererKit

/// Hands-free is on-device only, and the README says so in the app's own words.
///
/// Through 2.0.9 `KeywordDetector` set `requiresOnDeviceRecognition = false` ("falls back to
/// server if model not downloaded"), so hands-free could send the microphone, spoken replies
/// included, to Apple — against the README's "nothing you say or type leaves your machine".
/// The app target is not unit-testable here (no XCTest), so the source itself is checked: no
/// file in the app may turn on-device recognition off, and the detector must turn it on.
///
/// The README states the same promise and fix as Settings → Dictation, word for word
/// (`HandsFreeBlock.noFallback`, `HandsFreeBlock.modelSteps`), so the two cannot drift.
func handsFreeOnDeviceFailures() -> [String] {
    var failures: [String] = []

    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    let detector = sources.appendingPathComponent("KeywordDetector.swift")
    guard let detectorText = try? String(contentsOf: detector, encoding: .utf8) else {
        return ["KeywordDetector.swift could not be read at \(detector.path)"]
    }
    let setsOnDevice = try! NSRegularExpression(pattern: #"requiresOnDeviceRecognition\s*=\s*true"#)
    if setsOnDevice.firstMatch(in: detectorText, range: NSRange(detectorText.startIndex..., in: detectorText)) == nil {
        failures.append("KeywordDetector.swift must set requiresOnDeviceRecognition = true")
    }

    // Nowhere in the app: a server fallback for any speech request.
    let offPattern = try! NSRegularExpression(pattern: #"requiresOnDeviceRecognition\s*=\s*(false|!)"#)
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
        for line in text.components(separatedBy: "\n") {
            let code = line.components(separatedBy: "//").first ?? line
            if offPattern.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil {
                failures.append("\(url.lastPathComponent): turns on-device recognition off — never a server fallback: \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }

    let readmePath = Hook.repoRoot.appendingPathComponent("README.md")
    guard let readme = try? String(contentsOf: readmePath, encoding: .utf8) else {
        return failures + ["README.md could not be read at \(readmePath.path)"]
    }
    for (name, sentence) in [("HandsFreeBlock.noFallback", HandsFreeBlock.noFallback),
                             ("HandsFreeBlock.modelSteps", HandsFreeBlock.modelSteps)]
    where !readme.contains(sentence) {
        failures.append("README.md must say \(name) word for word: \"\(sentence)\"")
    }
    if !readme.contains("Check Again") {
        failures.append("README.md must name the Check Again button the fix ends with")
    }
    return failures
}
