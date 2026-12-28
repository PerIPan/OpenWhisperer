import Foundation

/// One request to the app's local server (`TTSHTTPServer`), read from its bytes: what the server looks at.
///
/// It is read here and not in the server, so that it is tested on bytes. `LoopbackCaller` can refuse a
/// web page only for a header it is given, and a browser puts `Origin` behind a dozen others.
public struct HTTPRequest: Sendable, PrintsNoText {
    public let method: String
    public let path: String
    public let body: Data
    /// With the method, these decide whether a web browser sent the request (`LoopbackCaller`).
    public let origin: String?
    public let host: String?
    public let fetchSite: String?
    /// Who calls, if it says so. Only for `IntegrationCalls`: never logged, never stored.
    public let userAgent: String?
    /// "1" from a program that means to read the stream.
    public let events: String?

    /// The body can hold a text to speak and the name of who speaks.
    public var description: String { "\(method) \(path), \(body.count) bytes" }

    /// Parse an HTTP request from `buf`, returning nil if more bytes are still needed.
    public static func parse(_ buf: Data) -> HTTPRequest? {
        guard let sep = buf.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let header = String(data: buf[buf.startIndex..<sep.lowerBound], encoding: .utf8) else { return nil }
        let lines = header.components(separatedBy: "\r\n")
        let request = lines.first?.components(separatedBy: " ") ?? []
        guard request.count >= 2 else { return nil }

        func headerValue(_ name: String) -> String? {
            // First occurrence wins — a smuggled duplicate must not override the real one.
            lines.dropFirst().first { $0.lowercased().hasPrefix(name) }
                .map { String($0.dropFirst(name.count)).trimmingCharacters(in: .whitespaces) }
        }

        var contentLength = 0
        for line in lines.dropFirst() where line.lowercased().hasPrefix("content-length:") {
            contentLength = Int(line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        // A negative Content-Length satisfies the `>=` check below and then traps in
        // `subdata` (lowerBound > upperBound), killing the whole in-process menubar app.
        // One `nc` packet was enough.
        guard contentLength >= 0 else { return nil }
        let bodyStart = sep.upperBound
        guard buf.distance(from: bodyStart, to: buf.endIndex) >= contentLength else { return nil }
        let body = buf.subdata(in: bodyStart..<buf.index(bodyStart, offsetBy: contentLength))
        return HTTPRequest(method: request[0], path: request[1], body: body,
                           origin: headerValue("origin:"), host: headerValue("host:"),
                           fetchSite: headerValue("sec-fetch-site:"),
                           userAgent: headerValue("user-agent:"), events: headerValue("x-openwhisperer-events:"))
    }
}
