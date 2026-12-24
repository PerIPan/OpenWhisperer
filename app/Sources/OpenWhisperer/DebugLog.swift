import Foundation
import OpenWhispererKit

/// `paste_debug.log`, behind Settings → Advanced and Copy Diagnostics, whose report is made to be
/// shared: never log a word that was dictated, heard or spoken, only its length.
enum DebugLog {
    private static let queue = DispatchQueue(label: "com.openwhisperer.diaglog", qos: .utility)
    /// Used on `queue` only.
    private static let formatter = ISO8601DateFormatter()
    private static let file = CappedLog(url: Paths.appSupport.appendingPathComponent("paste_debug.log"),
                                        maxBytes: 256 * 1024)

    static func log(_ message: String) {
        let date = Date()
        queue.async { file.append("[\(formatter.string(from: date))] \(message)") }
    }

    /// Delete what Hands-Free wrote here through 2.1.1: everything it heard. A no-op afterwards.
    static func removeHeardText() {
        queue.async { file.removeHeardText() }
    }
}
