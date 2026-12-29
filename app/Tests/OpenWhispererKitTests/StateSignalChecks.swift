import Foundation
import OpenWhispererKit
import os

/// Checks for `StateSignal`: every signal is heard, at once and on the thread that posts it. One that is
/// left out, put off or not heard leaves the readers of `GET /v1/events` with a state that is not true,
/// and nothing tells them.
func stateSignalFailures() -> [String] {
    /// Used by one thread at a time.
    final class Ear: @unchecked Sendable {
        private(set) var threads: [ObjectIdentifier] = []
        func hear() { threads.append(ObjectIdentifier(Thread.current)) }
    }
    let first = Ear(), second = Ear()
    let observers = [StateSignal.observe { first.hear() }, StateSignal.observe { second.hear() }]

    // A short dictation turns `recording` true and false within milliseconds.
    @Sendable func missed() -> Int? {
        let thread = ObjectIdentifier(Thread.current)
        for count in 1...200 {
            let before = first.threads.count
            StateSignal.post()
            if first.threads.count != before + 1 || first.threads.last != thread || second.threads != first.threads {
                return count
            }
        }
        return nil
    }
    let here = missed()
    // The first, until the thread has told: a signal that waits for the main thread, which waits here, would never end.
    let there = OSAllocatedUnfairLock<Int?>(initialState: 1), done = DispatchSemaphore(value: 0)
    Thread { let count = missed(); there.withLock { $0 = count }; done.signal() }.start()
    _ = done.wait(timeout: .now() + 5)
    var failures: [String] = []
    for (count, thread) in [(here, "the main thread"), (there.withLock { $0 }, "another thread")] {
        guard let count else { continue }
        failures.append("StateSignal: signal \(count) of 200 in a row, posted on \(thread), must be heard by every observer, once, on that thread and before post() returns")
    }

    let heard = first.threads.count
    NotificationCenter.default.post(name: Notification.Name("SomethingElse"), object: nil)
    if first.threads.count != heard { failures.append("StateSignal: hears a notification that is not its own") }
    StateSignal.forget(observers[0])
    StateSignal.post()
    if first.threads.count != heard || second.threads.count != heard + 1 {
        failures.append("StateSignal: forget() must end one observer and leave the other")
    }
    StateSignal.forget(observers[1])
    return failures
}
