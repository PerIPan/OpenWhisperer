import Foundation

/// The app ships fonts and programs of others: each licence text must be in the repo, named in
/// THIRD_PARTY_NOTICES.md and copied into the bundle, and a missing font must stop the build.
func bundledLicencesFailures() -> [String] {
    var failures: [String] = []
    let folder = Hook.repoRoot.appendingPathComponent("app/Resources/licenses")
    guard let notices = try? String(contentsOf: Hook.repoRoot.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8),
          let dmg = try? String(contentsOf: Hook.repoRoot.appendingPathComponent("app/build-dmg.sh"), encoding: .utf8)
    else { return ["bundled licences: THIRD_PARTY_NOTICES.md or build-dmg.sh unreadable"] }

    let expected = ["HankenGrotesk-OFL.txt", "Fraunces-OFL.txt", "jq-COPYING.txt", "WhisperKit-LICENSE.txt",
                    "WhisperKit-NOTICES.txt", "swift-argument-parser-LICENSE.txt"]
    for name in expected {
        let text = (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? ""
        if !text.lowercased().contains("copyright") { failures.append("app/Resources/licenses/\(name) is missing or empty") }
        if !notices.contains(name) { failures.append("THIRD_PARTY_NOTICES.md doesn't name \(name)") }
    }
    if !dmg.contains("cp -R \"$SCRIPT_DIR/Resources/licenses\"") { failures.append("build-dmg.sh doesn't bundle Resources/licenses") }
    for line in dmg.components(separatedBy: "\n") where line.contains(".ttf\"") && line.contains("|| true") {
        failures.append("build-dmg.sh lets a missing font pass: \(line)")
    }

    let resolved = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("app/Package.resolved"), encoding: .utf8)) ?? ""
    if let range = resolved.range(of: #"WhisperKit\.git[^}]*"version" : "([0-9.]+)""#, options: .regularExpression),
       let version = resolved[range].components(separatedBy: "\"").dropLast().last {
        if !notices.contains("WhisperKit \(version) ") { failures.append("THIRD_PARTY_NOTICES.md must name WhisperKit \(version), the resolved version") }
    } else {
        failures.append("Package.resolved: WhisperKit's version not found")
    }
    return failures
}
