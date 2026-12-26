import Foundation

/// How a saved auto-focus target string is interpreted.
///
/// The `auto_focus_app` flat file holds one of two forms:
/// - `bundleid:<id>` — an app chosen from the installed-apps picker (matched by
///   `bundleIdentifier`).
/// - a bare display name — a curated favorite or a custom-typed name (matched by
///   `localizedName`). This is also the legacy format, so old values keep working.
///
/// Centralized here (instead of an inline `contains(".")` guess scattered across
/// the UI and the resolver) so the contract has one tested source of truth.
public enum FocusTarget: Equatable {
    case bundleID(String)
    case name(String)

    public static let bundleIDPrefix = "bundleid:"

    /// Classify a stored `auto_focus_app` value.
    public static func parse(_ stored: String) -> FocusTarget {
        if stored.hasPrefix(bundleIDPrefix) {
            return .bundleID(String(stored.dropFirst(bundleIDPrefix.count)))
        }
        return .name(stored)
    }

    /// What to store for the chosen target, or nil while there is none (Custom… without a name):
    /// the file must then go. Keeping it left dictation going to the previous target while Settings
    /// showed Custom.
    public static func stored(_ chosen: String) -> String? {
        let value = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Shown beside the empty Custom… field.
    public static let customNameHint = "Enter an app name. Until then, dictation goes to the app in front."

    /// The string to persist for an installed-app pick.
    public static func tag(bundleID: String) -> String {
        bundleIDPrefix + bundleID
    }

    /// Any app in the same form, for `GET /v1/state`: by its bundle id, else by its name as macOS
    /// shows it. Nil when it has neither.
    public static func naming(bundleID: String?, name: String?) -> String? {
        if let bundleID, !bundleID.isEmpty { return tag(bundleID: bundleID) }
        return name.flatMap { $0.isEmpty ? nil : $0 }
    }
}
