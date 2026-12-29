/// When a download that is no longer wanted may be stopped.
///
/// WhisperKit fetches a model file by file, each file over a network session of its own. Cancelled
/// between two files, it can begin a request on a session that is already closed, which ends the app,
/// or go on with a file that nobody waits for. While the bytes of a file arrive neither can happen:
/// the session is in use, and no new one is begun. So a stop that is asked for waits for that moment.
public struct DownloadStop: Sendable {
    private var isAskedFor = false
    private var finishedFiles: Int64 = -1
    private var fractionAtFirst = 0.0

    public init() {}

    /// The user no longer wants the download.
    public mutating func ask() { isAskedFor = true }

    /// Take in a report of the download, and say whether to stop it now: a stop was asked for, and
    /// more of the same file is here than at the first report for it. That first one comes before the
    /// file's request is sent, also for a file whose beginning is already on disk.
    /// - Parameters:
    ///   - finishedFiles: how many files are whole. A new number is a new file.
    ///   - fraction: how far the download is, from 0 to 1.
    public mutating func isDue(finishedFiles: Int64, fraction: Double) -> Bool {
        if finishedFiles != self.finishedFiles {
            self.finishedFiles = finishedFiles
            fractionAtFirst = fraction
        }
        return isAskedFor && fraction > fractionAtFirst
    }
}
