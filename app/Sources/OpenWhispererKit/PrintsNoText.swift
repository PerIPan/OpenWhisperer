/// A value that holds a dictated or spoken text, or the name of who speaks, and shows neither when it is
/// printed: not in a log, not in a file, not in `dump()`.
///
/// `description` says what it may show, such as the length. A new type that holds a text or a name takes
/// this too, with a line in `printsNoTextFailures` (the Kit's tests).
public protocol PrintsNoText: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {}

extension PrintsNoText {
    public var debugDescription: String { description }
    /// `dump()` and a `Mirror` do not stop at `description`: without this they show every stored value.
    public var customMirror: Mirror { Mirror(self, children: ["shown": description]) }
}
