import Foundation

/// The README's download link must name the version `Info.plist` ships.
///
/// It drifted once: 2.0.7 shipped with the README's Install link, its `xattr` example and its
/// build-output line all still saying 2.0.6, so anyone arriving from GitHub downloaded the
/// previous release (the site was right; only the README was stale). A version bump now fails
/// this check until every DMG name and release URL in the README follows it.
///
/// Version-agnostic wording (`OpenWhisperer-<version>.dmg`) is ignored on purpose — only a
/// concrete `X.Y.Z` can go stale.
///
/// The version's release note is held too (`releaseNoteFailures`, below).
func readmeVersionFailures() -> [String] {
    var failures: [String] = []

    let plistPath = Hook.repoRoot.appendingPathComponent("app/Resources/Info.plist")
    let readmePath = Hook.repoRoot.appendingPathComponent("README.md")
    guard let plist = try? String(contentsOf: plistPath, encoding: .utf8) else {
        return ["Info.plist could not be read at \(plistPath.path)"]
    }
    guard let readme = try? String(contentsOf: readmePath, encoding: .utf8) else {
        return ["README.md could not be read at \(readmePath.path)"]
    }

    func plistValue(_ key: String) -> String? {
        let pattern = "<key>\(key)</key>\\s*<string>([^<]+)</string>"
        let regex = try! NSRegularExpression(pattern: pattern)
        guard let m = regex.firstMatch(in: plist, range: NSRange(plist.startIndex..., in: plist)),
              let r = Range(m.range(at: 1), in: plist) else { return nil }
        return String(plist[r])
    }

    guard let shortVersion = plistValue("CFBundleShortVersionString") else {
        return ["Info.plist: CFBundleShortVersionString not found"]
    }
    // AGENTS.md: the two keys move together; build-dmg.sh names the DMG from the short one.
    if let build = plistValue("CFBundleVersion"), build != shortVersion {
        failures.append("Info.plist: CFBundleVersion \(build) != CFBundleShortVersionString \(shortVersion) — bump both together")
    }

    // Every concrete version the README attaches to a DMG name or to this repo's release URL.
    let patterns = [
        #"OpenWhisperer-(\d+\.\d+\.\d+)\.dmg"#,
        #"PerIPan/OpenWhisperer/releases/download/v(\d+\.\d+\.\d+)/"#,
    ]
    var seen = 0
    for pattern in patterns {
        let regex = try! NSRegularExpression(pattern: pattern)
        for m in regex.matches(in: readme, range: NSRange(readme.startIndex..., in: readme)) {
            guard let r = Range(m.range(at: 1), in: readme), let whole = Range(m.range, in: readme) else { continue }
            seen += 1
            let version = String(readme[r])
            if version != shortVersion {
                let line = readme[..<whole.lowerBound].reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
                failures.append("README.md:\(line): `\(readme[whole])` says \(version), but Info.plist ships \(shortVersion)")
            }
        }
    }
    if seen == 0 {
        failures.append("README.md: no versioned download link found — the Install section lost its DMG link")
    }
    let changelog = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)) ?? ""
    return failures + releaseNoteFailures(readme: readme, changelog: changelog, version: shortVersion)
}

/// A release has its note in both files, in the same words: `## X.Y.Z` on top of CHANGELOG.md, which keeps
/// every note, and `### X.Y.Z` in the README, which keeps the two newest. Only the heading's level differs.
/// Nothing else notices a version that was raised without a note, or a word mended in one file only.
private func releaseNoteFailures(readme: String, changelog: String, version: String) -> [String] {
    struct Note { let version: String; let line: Int; let body: [String] }
    func notes(in lines: ArraySlice<String>, heading: String) -> [Note] {
        var notes: [Note] = []
        for (index, line) in zip(lines.indices, lines) {
            if line.range(of: "^\(heading) \\d+\\.\\d+\\.\\d+$", options: .regularExpression) != nil {
                notes.append(Note(version: String(line.dropFirst(heading.count + 1)), line: index + 1, body: []))
            } else if let last = notes.popLast() {
                notes.append(Note(version: last.version, line: last.line, body: last.body + [line]))
            }
        }
        // The empty lines before the next heading are no words of the note.
        return notes.map { Note(version: $0.version, line: $0.line, body: Array($0.body.reversed().drop { $0.isEmpty }.reversed())) }
    }

    let lines = readme.components(separatedBy: "\n")
    guard let start = lines.firstIndex(of: "## What's New"),
          let end = lines[start...].firstIndex(where: { $0.hasPrefix("**Earlier releases:**") }) else {
        return ["README.md must have its notes between \"## What's New\" and \"**Earlier releases:**\""]
    }
    let short = notes(in: lines[start..<end], heading: "###")
    let all = notes(in: changelog.components(separatedBy: "\n")[...], heading: "##")

    var failures: [String] = []
    if short.first?.version != version { failures.append("README.md: the first note under \"What's New\" must be \"### \(version)\", the version of Info.plist") }
    if all.first?.version != version { failures.append("CHANGELOG.md: the first note must be \"## \(version)\", the version of Info.plist") }
    if short.count != 2 || short.map(\.version) != all.prefix(2).map(\.version) {
        failures.append("README.md keeps the two newest notes of CHANGELOG.md (\(all.prefix(2).map(\.version).joined(separator: ", "))), and has \(short.map(\.version).joined(separator: ", "))")
    }
    for note in short {
        guard let whole = all.first(where: { $0.version == note.version }), whole.body != note.body else { continue }
        let same = zip(note.body, whole.body).prefix { $0 == $1 }.count
        failures.append("The note of \(note.version) must have the same words in both files: README.md:\(note.line + 1 + same) is not CHANGELOG.md:\(whole.line + 1 + same)")
    }
    return failures
}
