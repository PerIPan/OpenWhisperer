import Foundation

/// "Look again": something that `GET /v1/state` tells may have changed. `TTSHTTPServer` hears it for
/// the readers of `GET /v1/events`, reads the state itself and sends them what is new.
///
/// Posted from any thread and **after** the value is stored, never before: the server may read the
/// state at once, and nothing would tell it to look a second time. It carries no value, so a line can't
/// be older than the state, and a signal too many sends nothing.
public enum StateSignal {
    private static let name = Notification.Name("OpenWhispererStateMayHaveChanged")

    public static func post() { NotificationCenter.default.post(name: name, object: nil) }

    /// `heard` runs inside `post()`, on the thread that posts: it must only pass the word on. Ends
    /// with `forget`.
    public static func observe(_ heard: @escaping @Sendable () -> Void) -> any NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in heard() }
    }

    public static func forget(_ observer: any NSObjectProtocol) { NotificationCenter.default.removeObserver(observer) }
}
