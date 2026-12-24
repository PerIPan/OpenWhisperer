import Foundation

/// A text log that stays under `maxBytes`; `DiagLogTrim` decides what is kept.
///
/// Every writer of a file must share one `CappedLog` on one queue. Through 2.1.1 the keyword
/// detector wrote `paste_debug.log` by itself: it never applied the cap, and the rewrite that
/// did could drop its line.
public struct CappedLog: Sendable {
    public let url: URL
    public let maxBytes: Int

    public init(url: URL, maxBytes: Int) {
        self.url = url
        self.maxBytes = maxBytes
    }

    public func append(_ line: String) {
        let data = Data((line + "\n").utf8)
        guard FileManager.default.fileExists(atPath: url.path) else {
            try? data.write(to: url)
            return
        }
        applyCap()
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }

    /// Delete the lines with what Hands-Free heard, which 2.1.1 and earlier wrote.
    public func removeHeardText() {
        guard let data = try? Data(contentsOf: url) else { return }
        let text = String(decoding: data, as: UTF8.self)
        let kept = DiagLogTrim.withoutHeardText(text)
        guard kept != text else { return }
        try? Data(kept.utf8).write(to: url, options: .atomic)
    }

    private func applyCap() {
        guard let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int,
              size > maxBytes,
              let data = try? Data(contentsOf: url),
              let trimmed = DiagLogTrim.trimmed(data, maxBytes: maxBytes) else { return }
        try? trimmed.write(to: url, options: .atomic)
    }
}
