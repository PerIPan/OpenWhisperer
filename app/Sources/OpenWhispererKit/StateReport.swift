import Foundation

/// The answer of `GET /v1/state`: what the app is doing now, for other programs on this Mac (one
/// may ask once a second). They rely on the keys, so a key is never renamed or left out.
public struct StateReport {
    private let fields: [String: Any]

    /// - Parameters:
    ///   - version: `CFBundleShortVersionString`; nil outside a packaged app, which reads "dev".
    ///   - recording: a dictation is under way, until its text is typed or dropped.
    ///   - speaking: a text sounds, is being synthesized or waits.
    ///   - muted: Mute Spoken Replies is on.
    ///   - autoSubmit, handsFree: either way the app presses Enter after a dictation (`submits`).
    ///   - storedFocus: the content of `auto_focus_app`, nil without one.
    ///   - target: the app the newest dictation is typed into, App Focus or not, in the same form
    ///     (`FocusTarget.naming`); nil until there was one.
    public init(version: String?, recording: Bool, speaking: Bool, muted: Bool,
                autoSubmit: Bool, handsFree: Bool, storedFocus: String?, target: String?) {
        fields = [
            "app": "OpenWhisperer",
            "version": version.flatMap { $0.isEmpty ? nil : $0 } ?? "dev",
            "recording": recording,
            "speaking": speaking,
            "muted": muted,
            "submits": autoSubmit || handsFree,
            "focus": storedFocus.flatMap(FocusTarget.stored) ?? NSNull(),
            "target": target ?? NSNull(),
        ]
    }

    public var json: Data {
        (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes]))
            ?? Data(#"{"error":"internal error"}"#.utf8)
    }
}
