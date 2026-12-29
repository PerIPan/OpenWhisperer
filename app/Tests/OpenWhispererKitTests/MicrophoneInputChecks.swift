import OpenWhispererKit

/// Checks for `MicrophoneInput` and `MicrophoneRecovery`.
func microphoneInputFailures() -> [String] {
    var failures: [String] = []
    // A Mac without an input device reports 0 channels at 0 Hz; a tap on that ends the app.
    for (channels, rate, expected) in [(UInt32(1), 48_000.0, true), (2, 44_100, true), (0, 0, false),
                                       (0, 48_000, false), (1, 0, false)]
    where MicrophoneInput.isConnected(channels: channels, sampleRate: rate) != expected {
        failures.append("MicrophoneInput.isConnected(\(channels) channels, \(rate) Hz) is \(!expected)")
    }

    // The overlay shows it in place of a recording, so it says that nothing is recorded, and where
    // to allow it, by the whole path to the list: the pane is under Privacy & Security.
    for word in ["Not recording", "System Settings, Privacy & Security, Microphone"] where !MicrophoneInput.notAllowed.contains(word) {
        failures.append("MicrophoneInput.notAllowed must say \"\(word)\"")
    }

    // A microphone that never comes back: tried again a few times, then given up.
    var recovery = MicrophoneRecovery()
    var now = 100.0, tries = 0
    while let wait = recovery.nextTry(at: now), tries < 50 {
        tries += 1
        now += wait
    }
    if tries != MicrophoneRecovery.limit { failures.append("MicrophoneRecovery: \(tries) tries, expected \(MicrophoneRecovery.limit)") }
    if !(now - 100 > 2 && now - 100 < 5) { failures.append("MicrophoneRecovery: gave up after \(now - 100) s; keep it between 2 and 5") }
    if recovery.nextTry(at: now + 0.1) != nil { failures.append("MicrophoneRecovery: went on after giving up") }

    // The next change, later on, starts afresh.
    if recovery.nextTry(at: now + 60) != MicrophoneRecovery.firstDelay {
        failures.append("MicrophoneRecovery: a change a minute later was not tried")
    }

    // Opening a headset's microphone can change the input again, each time: that must end too.
    var restless = MicrophoneRecovery()
    var opened = 0
    now = 100
    while let wait = restless.nextTry(at: now), opened < 50 {
        opened += 1
        now += wait + 0.4
    }
    if opened != MicrophoneRecovery.limit { failures.append("MicrophoneRecovery: a restless input was opened \(opened) times") }
    return failures
}
