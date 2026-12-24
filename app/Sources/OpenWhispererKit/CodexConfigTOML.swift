import Foundation

/// Line-based editing of `~/.codex/config.toml`, scoped to our own `speak` server table and the
/// hook tables we once wrote inline. The hook itself now lives in `~/.codex/hooks.json` (Codex
/// loads both representations but warns when one layer carries both). Everything else — `[features]
/// hooks = true`, `[hooks.state]` trust hashes, foreign hooks and servers — stays byte-for-byte as
/// found. No TOML parser: the file is split into sections at table headers, and only sections that
/// are unmistakably ours are changed or dropped.
public enum CodexConfigTOML {
    /// A table header's dotted key, with quotes and spaces resolved: `["a", "b"]` for `[ a."b" ]`.
    private struct Header: Equatable {
        var key: [String]
        var isArray = false
    }

    private static let groupHeader = Header(key: ["hooks", "UserPromptSubmit"], isArray: true)
    private static let hookHeader = Header(key: ["hooks", "UserPromptSubmit", "hooks"], isArray: true)
    private static let serverKey = ["mcp_servers", "OpenWhisperer"]

    /// A table header (or the preamble before the first one) plus the lines under it, blank
    /// lines included, so dropping a section takes its spacing with it.
    private struct Section {
        /// Nil for the preamble.
        var header: Header?
        var lines: [String]

        var body: ArraySlice<String> { header == nil ? lines[...] : lines.dropFirst() }
        var hasContent: Bool {
            body.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        var isOwnHookTable: Bool {
            header == hookHeader && body.contains { line in
                assignedKey(line) == ["command"] && HookCommand.isOwn(line)
            }
        }
        /// Comments after the table's last line. They belong to whatever follows, so they stay
        /// when the table is dropped.
        var closingComments: [String] {
            let trimmed = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            let last = trimmed.lastIndex { !$0.isEmpty && !$0.hasPrefix("#") } ?? 0
            guard let first = trimmed[(last + 1)...].firstIndex(where: { $0.hasPrefix("#") }) else { return [] }
            return Array(lines[first...])
        }
    }

    private static func sections(_ toml: String) -> [Section] {
        var out: [Section] = []
        var current = Section(header: nil, lines: [])
        for line in toml.components(separatedBy: "\n") {
            guard let header = header(line) else {
                current.lines.append(line)
                continue
            }
            if current.header != nil || !current.lines.isEmpty { out.append(current) }
            current = Section(header: header, lines: [line])
        }
        out.append(current)
        return out
    }

    private static func joined(_ sections: [Section]) -> String {
        sections.flatMap(\.lines).joined(separator: "\n")
    }

    private static func header(_ line: String) -> Header? {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("[") else { return nil }
        let isArray = t.hasPrefix("[[")
        return dottedKey(t.dropFirst(isArray ? 2 : 1), until: "]").map { Header(key: $0, isArray: isArray) }
    }

    /// The key a `key = value` line sets, or `nil` for a comment or a blank line.
    private static func assignedKey(_ line: String) -> [String]? {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("#") ? nil : dottedKey(t[...], until: "=")
    }

    /// The parts of a dotted key, up to the first `end` outside quotes. Reading to that character
    /// also cuts a trailing comment: one holding a "]" once hid our table, and a duplicate
    /// (invalid TOML, which Codex refuses to load at all) was appended.
    private static func dottedKey(_ text: Substring, until end: Character) -> [String]? {
        var parts: [String] = [], part = "", quote: Character?
        for c in text {
            if let q = quote {
                if c == q { quote = nil } else { part.append(c) }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == "." {
                parts.append(part)
                part = ""
            } else if c == end {
                return parts + [part]
            } else if !c.isWhitespace {
                part.append(c)
            }
        }
        return nil
    }

    // MARK: - The hook we once wrote inline

    /// True while the pre-hooks.json app's inline `[[hooks.UserPromptSubmit.hooks]]` table is
    /// still there — the cue that an install needs migrating.
    public static func hasOwnInlineHook(_ toml: String) -> Bool {
        sections(toml).contains { $0.isOwnHookTable }
    }

    /// Remove our inline hook table, the bare `[[hooks.UserPromptSubmit]]` we wrote to hold it
    /// (only if nothing else is left in it), and the legacy `notify = [...]` line of the
    /// pre-MCP Stop-style hook. Returns the input unchanged when none of those are present.
    public static func strippingOwnHooks(from toml: String) -> String {
        let lines = toml.components(separatedBy: "\n").filter { !isOwnNotifyLine($0) }
        let secs = sections(lines.joined(separator: "\n"))
        return joined(dropping(secs) { i in
            if secs[i].isOwnHookTable { return true }
            guard secs[i].header == groupHeader, !secs[i].hasContent else { return false }
            let hooks = secs[(i + 1)...].prefix { $0.header == hookHeader }
            return !hooks.isEmpty && hooks.allSatisfy(\.isOwnHookTable)
        })
    }

    /// The sections without those at the indices `isOurs` picks. What a user wrote after one of
    /// them stays, and so does the newline at the end of the file.
    private static func dropping(_ sections: [Section], where isOurs: (Int) -> Bool) -> [Section] {
        var kept: [Section] = []
        for (i, section) in sections.enumerated() {
            guard isOurs(i) else { kept.append(section); continue }
            var left = section.closingComments
            if left.isEmpty, i == sections.count - 1, section.lines.last == "", kept.last?.lines.last.map({ $0 != "" }) ?? false {
                left = [""]
            }
            if left.isEmpty { continue }
            if kept.isEmpty { kept.append(Section(header: nil, lines: [])) }
            kept[kept.count - 1].lines += left
        }
        return kept
    }

    /// `notify = [...]` naming our old hook — matched on the bare key so `notify_on_error` and a
    /// user's unrelated notify are left alone.
    private static func isOwnNotifyLine(_ line: String) -> Bool {
        assignedKey(line) == ["notify"] && HookCommand.isOwn(line)
    }

    // MARK: - Our `speak` server

    /// How our server is written in the file.
    public enum SpeakServer: Equatable {
        case absent
        /// `[mcp_servers.OpenWhisperer]`, the form Connect writes, with its `url`.
        case table(url: String?)
        /// Any other form (an inline table, dotted keys), with the lines that hold it. TOML allows
        /// a table to be defined once only, so ours can't be added beside it.
        case otherForm(lines: String)
    }

    /// Our server as it stands. A commented-out table counts as absent.
    public static func speakServer(in toml: String) -> SpeakServer {
        let secs = sections(toml)
        if let own = secs.first(where: { $0.header == Header(key: serverKey) }) {
            let line = own.body.first { assignedKey($0) == ["url"] }
            return .table(url: line.flatMap(urlValue)?.value)
        }
        var lines: [String] = []
        for section in secs where section.header == nil || section.header == Header(key: ["mcp_servers"]) {
            lines += section.body.filter { line in
                guard let key = assignedKey(line) else { return false }
                let full = (section.header?.key ?? []) + key
                return full == ["mcp_servers"] || full.starts(with: serverKey)
            }
        }
        return lines.isEmpty ? .absent : .otherForm(lines: lines.joined(separator: "\n"))
    }

    /// Point our `[mcp_servers.OpenWhisperer]` table at `url`, adding the table when it's
    /// missing. Only the value of that table's `url` changes — another key in it (a user's
    /// `startup_timeout_sec`), a comment and every other table stay byte-for-byte. Idempotent.
    /// `nil` when our server is in a form that can't be edited safely.
    public static func settingOwnMCPServerURL(_ url: String, in toml: String) -> String? {
        switch speakServer(in: toml) {
        case .otherForm(let lines):
            return lines.contains("\"\(url)\"") || lines.contains("'\(url)'") ? toml : nil
        case .absent:
            var out = toml
            while !out.isEmpty && !out.hasSuffix("\n\n") { out += "\n" }
            return out + "[mcp_servers.OpenWhisperer]\nurl = \"\(url)\"\n"
        case .table:
            var secs = sections(toml)
            guard let i = secs.firstIndex(where: { $0.header == Header(key: serverKey) }) else { return nil }
            if let j = secs[i].lines.indices.dropFirst().first(where: { assignedKey(secs[i].lines[$0]) == ["url"] }) {
                guard let old = urlValue(secs[i].lines[j]) else { return nil }
                secs[i].lines[j].replaceSubrange(old.range, with: url)
            } else {
                secs[i].lines.insert("url = \"\(url)\"", at: 1)
            }
            return joined(secs)
        }
    }

    /// Drop our server table and its subtables (Codex adds one when the user approves the tool).
    /// `nil` when our server is in a form that can't be edited safely.
    public static func removingOwnMCPServer(from toml: String) -> String? {
        if case .otherForm = speakServer(in: toml) { return nil }
        let secs = sections(toml)
        return joined(dropping(secs) { secs[$0].header?.key.starts(with: serverKey) ?? false })
    }

    /// The text between the quotes of a `url = "…"` line.
    private static func urlValue(_ line: String) -> (value: String, range: Range<String.Index>)? {
        guard let equals = line.firstIndex(of: "="),
              let open = line[line.index(after: equals)...].firstIndex(where: { !$0.isWhitespace }),
              line[open] == "\"" || line[open] == "'" else { return nil }
        let start = line.index(after: open)
        guard let end = line[start...].firstIndex(of: line[open]) else { return nil }
        return (String(line[start..<end]), start..<end)
    }
}
