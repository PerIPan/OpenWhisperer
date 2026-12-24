import Foundation

/// The `{"hooks": {Event: [{"matcher"?: …, "hooks": [{"type", "command", …}]}]}}` document that
/// Claude Code's `~/.claude/settings.json` and Codex's `~/.codex/hooks.json` both use for
/// lifecycle hooks. Both files are shared with other tools (Herdr keeps a SessionStart entry in
/// Codex's), so every edit here is scoped to our own entries: foreign events, foreign groups,
/// and foreign hooks inside a group we share all come through untouched. Pure Foundation so the
/// merge is unit-testable under Command Line Tools.
public enum HooksJSON {
    private static func isOwnEntry(_ entry: [String: Any]) -> Bool {
        (entry["command"] as? String).map(HookCommand.isOwn) ?? false
    }

    /// Drop our hooks under `event`. A group that held only ours goes with them; a group we
    /// share keeps its other hooks; an event left with no groups is removed from `hooks`.
    public static func removingOwnHooks(from root: [String: Any], event: String) -> [String: Any] {
        var root = root
        guard var hooks = root["hooks"] as? [String: Any],
              let groups = hooks[event] as? [[String: Any]] else { return root }
        let kept: [[String: Any]] = groups.compactMap { group in
            guard let inner = group["hooks"] as? [[String: Any]] else { return group }
            let foreign = inner.filter { !isOwnEntry($0) }
            if foreign.count == inner.count { return group }
            if foreign.isEmpty { return nil }
            var trimmed = group
            trimmed["hooks"] = foreign
            return trimmed
        }
        if kept.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = kept }
        root["hooks"] = hooks
        return root
    }

    /// Register `hook` under `event`. An earlier entry of ours is rewritten where it stands: Codex
    /// ties its trust in a hook to the hook's position in the file, so moving ours would make it
    /// ask again about every other tool's hook after it. Keys the user added to the entry stay,
    /// further entries of ours go, and a first one gets a group of its own at the end. Idempotent.
    public static func upsertingOwnHook(in root: [String: Any], event: String, hook: [String: Any]) -> [String: Any] {
        var root = root
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        var groups = hooks[event] as? [[String: Any]] ?? []
        var placed = false
        groups = groups.compactMap { group in
            guard let inner = group["hooks"] as? [[String: Any]], inner.contains(where: isOwnEntry) else { return group }
            let kept: [[String: Any]] = inner.compactMap { entry in
                guard isOwnEntry(entry) else { return entry }
                if placed { return nil }
                placed = true
                var updated = entry.merging(hook) { old, _ in old }
                updated["type"] = hook["type"]
                updated["command"] = hook["command"]
                // With `args` the command is a program's path and not a shell line.
                updated.removeValue(forKey: "args")
                return updated
            }
            if kept.isEmpty { return nil }
            var group = group
            group["hooks"] = kept
            return group
        }
        if !placed { groups.append(["hooks": [hook]]) }
        hooks[event] = groups
        root["hooks"] = hooks
        return root
    }

    /// Whether `event` can be edited: its groups are absent or in the shape above. In any other
    /// shape an edit would drop what is there, so the caller must refuse.
    public static func canEdit(_ root: [String: Any], event: String) -> Bool {
        guard let hooks = root["hooks"] else { return true }
        guard let hooks = hooks as? [String: Any] else { return false }
        return hooks[event] == nil || hooks[event] is [[String: Any]]
    }

    public static func containsOwnHook(_ root: [String: Any], event: String) -> Bool {
        ownCommand(in: root, event: event) != nil
    }

    /// The command of our first entry under `event`, or `nil` when there is none.
    public static func ownCommand(in root: [String: Any], event: String) -> String? {
        let groups = (root["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
        return groups.flatMap { ($0["hooks"] as? [[String: Any]]) ?? [] }
            .first(where: isOwnEntry)?["command"] as? String
    }

    /// The object a JSON config file holds, read for a read-modify-write. No file (`nil`) and a
    /// file of only whitespace are an empty object: there is nothing in them to lose. Anything
    /// that does not parse to an object returns `nil`, and the caller must then refuse to write:
    /// these files are shared with the user and other tools (permissions, env, other hooks), and
    /// writing only our entries over one that failed to parse would delete all of that.
    public static func existingObject(_ data: Data?) -> [String: Any]? {
        guard let data else { return [:] }
        if String(decoding: data, as: UTF8.self).allSatisfy(\.isWhitespace) { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Serialise in the style both files use: 2-space indent, `"key": value`, sorted keys,
    /// unescaped slashes. Foundation's `.prettyPrinted` writes `"key" : value` on Darwin and
    /// differs across platforms, so the structure is laid out here and only the leaves (strings,
    /// numbers, booleans, null) are handed to `JSONSerialization` for escaping.
    public static func render(_ root: [String: Any]) -> String? {
        var out = ""
        do { try write(root, indent: 0, into: &out) } catch { return nil }
        return out
    }

    private struct Unrenderable: Error {}

    private static func write(_ value: Any, indent: Int, into out: inout String) throws {
        let pad = String(repeating: " ", count: indent)
        let inner = pad + "  "
        if let dict = value as? [String: Any] {
            guard !dict.isEmpty else { out += "{}"; return }
            let keys = dict.keys.sorted()
            out += "{\n"
            for (i, key) in keys.enumerated() {
                out += inner
                try write(key, indent: 0, into: &out)
                out += ": "
                try write(dict[key]!, indent: indent + 2, into: &out)
                out += i + 1 < keys.count ? ",\n" : "\n"
            }
            out += pad + "}"
        } else if let array = value as? [Any] {
            guard !array.isEmpty else { out += "[]"; return }
            out += "[\n"
            for (i, item) in array.enumerated() {
                out += inner
                try write(item, indent: indent + 2, into: &out)
                out += i + 1 < array.count ? ",\n" : "\n"
            }
            out += pad + "]"
        } else {
            guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes]),
                  let leaf = String(data: data, encoding: .utf8) else { throw Unrenderable() }
            out += leaf
        }
    }
}
