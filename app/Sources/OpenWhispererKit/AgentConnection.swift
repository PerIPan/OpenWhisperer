import Foundation

/// Whether an agent can speak its replies, as Settings → Agents shows it.
public enum AgentConnection: Equatable {
    case notConnected
    /// Everything the agent needs is there and belongs to this copy of the app.
    case connected
    /// Part of our setup is there, but replies would not be spoken. The words finish the
    /// sentence "Incomplete: …".
    case incomplete(String)
    /// One of the agent's files can't be read, so nothing can be said about it.
    case unreadable(String)

    /// Whether there is something of ours to remove.
    public var hasEntries: Bool {
        switch self {
        case .connected, .incomplete: return true
        case .notConnected, .unreadable: return false
        }
    }

    /// One half of a connection: the hook, or the speak tool.
    public enum Half: Equatable {
        case absent
        case current
        case broken(String)
    }

    public static func from(hook: Half, speakTool: Half) -> AgentConnection {
        switch (hook, speakTool) {
        case (.absent, .absent): return .notConnected
        case (.current, .current): return .connected
        case (.broken(let what), _), (_, .broken(let what)): return .incomplete(what)
        case (.absent, .current): return .incomplete("the hook is missing")
        case (.current, .absent): return .incomplete("the speak tool is missing")
        }
    }

    /// The row's status line.
    public var statusText: String {
        switch self {
        case .notConnected: return "Not connected"
        case .connected: return "Connected"
        case .incomplete(let what): return "Incomplete: \(what)"
        case .unreadable(let what): return what
        }
    }
}
