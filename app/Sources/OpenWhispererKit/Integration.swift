import Foundation

/// A program on this Mac that uses the app's local server (`TTSHTTPServer`), shown in Settings →
/// Agents → Integrations. It calls the app; the app writes nothing into its files, so there is
/// nothing to connect. Another program needs only another case.
public enum Integration: CaseIterable, Sendable {
    case hcGUI

    public var name: String {
        switch self {
        case .hcGUI: return "hcGUI"
        }
    }

    /// The name it sends in the `User-Agent` header, alone or before a "/" and a version.
    public var product: String {
        switch self {
        case .hcGUI: return "hcGUI"
        }
    }

    public var whatItIs: String {
        switch self {
        case .hcGUI: return "A sidebar and a tab bar for herdr-core terminals and coding agents, in one Ghostty window."
        }
    }

    public var withOpenWhisperer: String {
        switch self {
        case .hcGUI: return "With its voice on, one line of Claude Code's answer to a dictated prompt is spoken by Open Whisperer; a voice can be chosen for each agent."
        }
    }

    /// Which answers it does not speak. The hook of a connected Claude Code claims the dictation, so
    /// its `speak` call is what is heard and hcGUI stays silent (hcGUI's README says the same). It
    /// claims only the exact words: after any change the note in `voice_turns` stays, and hcGUI, with
    /// its hooks there, takes it. "Let", not "make": with Auto-Submit it goes by the exact words too.
    /// "On request" is its key p ("Read aloud"): the last answer to any prompt, a claimed one included.
    public var limit: String {
        switch self {
        case .hcGUI: return "A Claude Code on this Mac that is connected above is read aloud by Open Whisperer itself, in the voice of Settings → Voice, not by hcGUI. Disconnect leaves it to hcGUI, which then needs its own two hooks on this Mac. Those hooks also let hcGUI read a connected Claude Code aloud: on request, and when a dictated prompt was not sent exactly as dictated."
        }
    }

    /// Why it can be running and yet not "Connected". hcGUI also calls with its voice off, when a person
    /// has it read an answer aloud or opens its list of voices: never say that it calls "only" then.
    public var whenItCalls: String {
        switch self {
        case .hcGUI: return "hcGUI calls about once a second while its voice is on. Its releases up to 1.3.0 have no voice."
        }
    }

    public var page: URL {
        switch self {
        case .hcGUI: return URL(string: "https://github.com/PerIPan/herdr-core-GUI")!
        }
    }

    // MARK: - Who called

    /// The integration a `User-Agent` names, or nil: the text before the first "/", or all of it,
    /// ignoring case. The value comes from any program on the Mac, so whatever is not one short
    /// product (more than 64 bytes, a space or a control character in the version, as several
    /// products and comments have) names nobody.
    public static func named(in userAgent: String?) -> Integration? {
        guard let userAgent, userAgent.utf8.count <= 64 else { return nil }
        let parts = userAgent.trimmingCharacters(in: .whitespaces)
            .split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let odd = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        if parts.count == 2, parts[1].rangeOfCharacter(from: odd) != nil { return nil }
        let product = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
        return allCases.first { $0.product.lowercased() == product }
    }

    /// How long before the look a call may have come to count as "Connected". hcGUI calls once a
    /// second while its voice is on.
    public static let callWindow: TimeInterval = 10

    /// Both times are uptime, never the wall clock, which can step (`HandsFreeGate.now`).
    public static func isConnected(lastCall: TimeInterval?, lookedAt now: TimeInterval) -> Bool {
        guard let lastCall else { return false }
        return (0...callWindow).contains(now - lastCall)
    }

    // MARK: - Words

    public static let title = "Integrations"
    public static let checkAgain = "Check again"

    /// What is shown was true at the look and is not kept up to date, so the help says so.
    public static let help = "Programs on this Mac that use Open Whisperer's local server. Nothing is written into their files. "
        + "Connected: the program called in the \(Int(callWindow)) seconds before this tab was opened or \(checkAgain) was pressed. "
        + "An open stream, a connection on which it is told each change, counts as a call. "
        + allCases.map(\.whenItCalls).joined(separator: " ")

    /// The agents' own words.
    public static func statusText(isConnected: Bool) -> String {
        (isConnected ? AgentConnection.connected : .notConnected).statusText
    }

    /// Beside the title while the section is closed; nil when nobody is connected.
    public static func summary(of connected: Set<Integration>) -> String? {
        let names = allCases.filter(connected.contains).map(\.name)
        return names.isEmpty ? nil : names.joined(separator: ", ") + " connected"
    }
}

/// When each integration last called, and how many streams (`GET /v1/events`) it has open: one time and
/// one number each, in memory only. The server's queue writes them and the main thread reads them, when
/// the user looks and at no other time.
public final class IntegrationCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var lastCalls: [Integration: TimeInterval] = [:]
    private var openStreams: [Integration: Int] = [:]

    public init() {}

    /// Does nothing for a caller that sends no name or an unknown one: `GET /v1/state` is asked
    /// once a second for hours. Returns who called, for `streamOpened`.
    @discardableResult
    public func note(userAgent: String?, at now: @autoclosure () -> TimeInterval = ProcessInfo.processInfo.systemUptime) -> Integration? {
        guard let integration = Integration.named(in: userAgent) else { return nil }
        let time = now()
        lock.withLock { lastCalls[integration] = time }
        return integration
    }

    /// The caller now reads the stream. It calls once and then only listens, so without this the light
    /// would go out 10 seconds later, while the program is connected best. Each one ends with
    /// `streamEnded`, or the light stays on for good.
    public func streamOpened(by integration: Integration?) {
        guard let integration else { return }
        lock.withLock { openStreams[integration, default: 0] += 1 }
    }

    public func streamEnded(by integration: Integration?) {
        guard let integration else { return }
        lock.withLock { openStreams[integration, default: 0] -= 1 }
    }

    /// Who is connected at this look.
    public func connected(at now: @autoclosure () -> TimeInterval = ProcessInfo.processInfo.systemUptime) -> Set<Integration> {
        lock.withLock {
            // Read under the lock, so that no call noted so far is later than the look.
            let time = now()
            return Set(Integration.allCases.filter {
                openStreams[$0, default: 0] > 0 || Integration.isConnected(lastCall: lastCalls[$0], lookedAt: time)
            })
        }
    }
}
