import Foundation

/// `build-dmg.sh` bundles jqlang's own jq release binary, pinned by sha256 — never `which jq`.
///
/// Through 2.1.0 it copied `which jq`. On a build Mac with Homebrew that is Homebrew's jq, linked
/// to /opt/homebrew's libjq and libonig, so the bundled jq did not start on a Mac without
/// Homebrew (macOS 14 has no /usr/bin/jq): the hooks read no prompt and no reply was spoken.
/// THIRD_PARTY_NOTICES must name the version that is pinned.
func jqBundleFailures() -> [String] {
    var failures: [String] = []
    let script = Hook.repoRoot.appendingPathComponent("app/build-dmg.sh")
    let notices = Hook.repoRoot.appendingPathComponent("THIRD_PARTY_NOTICES.md")
    guard let text = try? String(contentsOf: script, encoding: .utf8) else {
        return ["build-dmg.sh could not be read at \(script.path)"]
    }
    // Shell code only: drop comment lines so a comment can't stand in for the code.
    let code = text.split(separator: "\n", omittingEmptySubsequences: false)
        .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        .joined(separator: "\n")

    if code.range(of: #"(which|command -v)\s+jq"#, options: .regularExpression) != nil {
        failures.append("build-dmg.sh must not bundle the build Mac's own jq (`which jq`): it may need Homebrew's libraries")
    }
    func captures(_ pattern: String) -> [String] {
        let re = try! NSRegularExpression(pattern: pattern)
        return re.matches(in: code, range: NSRange(code.startIndex..., in: code)).compactMap {
            Range($0.range(at: 1), in: code).map { String(code[$0]) }
        }
    }
    let shas = captures(#"JQ_SHA256="([0-9a-f]{64})""#)
    if shas.count != 2 {
        failures.append("build-dmg.sh must pin jq's arm64 and amd64 binaries by sha256 (found \(shas.count) JQ_SHA256 pins)")
    }
    // The last thing before the copy: compare with the pin, and end the build on a mismatch. An
    // `exit 1` elsewhere in the script says nothing about jq.
    let mismatch = #"(?ms)^if [^\n]*"\$JQ_CACHE"[^\n]* != "\$JQ_SHA256" \]; then\n((?:(?!^fi$).)*)^fi\ncp "\$JQ_CACHE""#
    if captures(mismatch).first?.range(of: #"(?m)^\s*exit 1$"#, options: .regularExpression) == nil {
        failures.append("build-dmg.sh must stop (exit 1) on a jq whose sha256 differs from the pin, right before it copies jq into the app")
    }
    if !code.contains("curl -fL") {
        failures.append("build-dmg.sh must download jq with curl -f, so an HTTP error page is never bundled as jq")
    }
    guard let version = captures(#"JQ_VERSION="([0-9.]+)""#).first else {
        failures.append("build-dmg.sh: JQ_VERSION not found")
        return failures
    }
    if let n = try? String(contentsOf: notices, encoding: .utf8), !n.contains("jq \(version)") {
        failures.append("THIRD_PARTY_NOTICES.md must name jq \(version), the version build-dmg.sh bundles")
    }
    return failures
}
