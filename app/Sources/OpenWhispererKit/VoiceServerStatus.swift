import Foundation

/// Where the in-app voice server stands (`ServerManager` publishes it).
public enum VoiceServerStatus: String, Sendable, Equatable {
    case stopped = "Stopped"
    case starting = "Starting..."
    case running = "Running"
    case error = "Error"

    /// The port can be edited unless the server holds it. A failed start holds nothing: through
    /// 2.1.1 the field stayed locked there, and a taken port could not be changed.
    public var portIsEditable: Bool {
        switch self {
        case .stopped, .error: return true
        case .starting, .running: return false
        }
    }

    /// One line for Settings → Advanced, and whether it is good news, a problem or neither.
    public struct Line: Equatable, Sendable {
        public enum Kind: Sendable { case good, problem, neutral }
        public let text: String
        public let kind: Kind

        public init(_ text: String, _ kind: Kind) {
            self.text = text
            self.kind = kind
        }
    }

    /// - Parameters:
    ///   - reachable: whether the port answered; nil until it has been asked. Read only while the
    ///     server runs, as another program on the port can answer the same request.
    ///   - failure: why the server does not run.
    public func line(port: Int, reachable: Bool?, failure: String) -> Line {
        switch self {
        case .stopped: return Line("Stopped", .neutral)
        case .starting: return Line("Starting…", .neutral)
        case .error: return Line(failure, .problem)
        case .running:
            switch reachable {
            case nil: return Line("Checking port \(port)…", .neutral)
            case true?: return Line("Reachable on port \(port)", .good)
            case false?: return Line("Not reachable on port \(port)", .problem)
            }
        }
    }

    /// Why a start on `port` failed, in words.
    public static func startFailure(port: Int, inUse: Bool, reason: String) -> String {
        inUse ? "Port \(port) is used by another program."
              : "The voice server could not start on port \(port) (\(reason))."
    }

    /// Why a server that had started on `port` no longer runs, in words.
    public static func runFailure(port: Int, reason: String) -> String {
        "The voice server stopped by itself on port \(port) (\(reason))."
    }
}
