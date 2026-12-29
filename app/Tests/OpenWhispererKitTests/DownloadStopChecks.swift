import OpenWhispererKit

/// When a download that is no longer wanted may be stopped: only while the bytes of a file arrive.
/// At every other moment the cancel can end the app, or leave a file that goes on coming by itself.
func downloadStopFailures() -> [String] {
    var failures: [String] = []

    /// Reports as WhisperKit's downloader sends them, with the stop asked for before one of them.
    /// Returns the numbers of the reports at which the download is to be stopped.
    func stops(asked: Int?, _ reports: [(files: Int64, fraction: Double)]) -> [Int] {
        var stop = DownloadStop()
        return reports.enumerated().compactMap { number, report in
            if number == asked { stop.ask() }
            return stop.isDue(finishedFiles: report.files, fraction: report.fraction) ? number : nil
        }
    }
    func check(_ label: String, _ got: [Int], _ want: [Int]) {
        if got != want { failures.append("DownloadStop: \(label): stops at reports \(got), expected \(want)") }
    }

    // Four files: a small one, a large one from the beginning, a small one, a large one with its half
    // here already. The first report for each comes before its request is sent.
    let reports: [(files: Int64, fraction: Double)] = [
        (0, 0), (1, 0.25), (1, 0.33), (1, 0.42), (2, 0.5), (3, 0.875), (3, 0.9), (3, 0.95), (4, 1),
    ]
    check("nobody asked", stops(asked: nil, reports), [])
    check("asked before the start", stops(asked: 0, reports), [2, 3, 6, 7])
    check("asked while a large file comes", stops(asked: 3, reports), [3, 6, 7])
    check("asked between two files", stops(asked: 4, reports), [6, 7])
    check("a file that was begun earlier is not under way at its first report", stops(asked: 5, reports), [6, 7])
    check("asked at the last piece: the download is done", stops(asked: 8, reports), [])

    // A report can come twice, and a file can end exactly with its last piece.
    check("the same report again is no piece", stops(asked: 0, [(2, 0.5), (2, 0.5), (2, 0.5)]), [])
    check("a file that ends with a piece is over", stops(asked: 1, [(0, 0), (1, 0.5), (1, 0.5)]), [])
    return failures
}
