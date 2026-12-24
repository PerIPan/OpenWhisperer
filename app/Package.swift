// swift-tools-version: 6.2
//
// Tools 6.2 were chosen to reach FluidAudio's `NemoTextProcessing` trait; FluidAudio is gone
// (3 Nov 2026), and the version is left as it is rather than changed without a reason. Language
// mode stays v5 per target: tools 6.x would otherwise default to Swift 6 strict concurrency,
// which this codebase does not yet satisfy (the singletons and the audio-thread flag).
import PackageDescription

let package = Package(
    name: "OpenWhisperer",
    platforms: [.macOS(.v14)],
    dependencies: [
        // STT: WhisperKit (CoreML / ANE). Restored 2026-07-30 at the owner's request,
        // reversing the 2026-07-13 migration to Parakeet.
        //
        // Un-forked 2026-09-02: argmaxinc shipped the fix, which was the one condition the
        // fork pin was waiting on.
        //
        // The bug: with `promptTokens` set, the decode loop force-feeds the prompt and the
        // completion check still honored an EOT sampled mid-prefill. large-v3 turbo predicts
        // <|endoftext|> there deterministically, so ANY non-empty stt_vocabulary made every
        // dictation return an EMPTY transcript — recording ran, nothing was typed. That is
        // why this was pinned to a fork of v1.0.0 carrying a one-line `!isPrefill` gate.
        //
        // Upstream PR #514 ("Fix empty transcription when promptTokens are set", co-authored
        // by the same person who wrote the fork patch) fixes it more thoroughly — a logits
        // filter plus a prefill rework, with ~200 lines of new unit tests — and shipped in
        // v1.1.0 (2026-08-06). Verified #514 is an ancestor of that tag before switching.
        //
        // Do NOT go back to hakanensari/WhisperKit's `main`: it is *diverged*, missing both
        // v1.0.0 and the EOT fix, so it is a downgrade, not an upgrade. The fork itself stays
        // reachable, but nothing here needs it any more.
        // 1.2.0 (18 Dec 2026) is the floor: before it, a chunk of a long dictation that failed on the
        // Neural Engine went missing without an error, and noSpeechProb was never computed.
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "1.2.0"),
        // TTS: none. FluidAudio (Kokoro, then Supertonic-3 too) was dropped on 3 Nov 2026, when the
        // owner removed both engines: Pocket TTS is the only one, and it is a bundled program
        // (`Contents/Helpers/pocket-tts`, pinned by `build-dmg.sh`), not a package. Nothing else
        // used FluidAudio — not its NemoTextProcessing trait (opted out with `traits: []` since
        // 0.15.7), and Kokoro's `NumberNormalizer` was our own code, deleted with Kokoro.
    ],
    targets: [
        // Pure, dependency-free logic that is unit-tested in isolation
        // (no AppKit / AVFoundation / WhisperKit), so it builds and runs fast.
        .target(
            name: "OpenWhispererKit",
            path: "Sources/OpenWhispererKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "OpenWhisperer",
            dependencies: [
                "OpenWhispererKit",
                .product(name: "WhisperKit", package: "WhisperKit"),
            ],
            path: "Sources/OpenWhisperer",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Test harness as a plain executable: this machine has Command Line Tools
        // only (no XCTest / swift-testing module). Run with: `swift run OpenWhispererKitTests`
        // (exits non-zero on any failure). Swap for an XCTest target once full Xcode is installed.
        .executableTarget(
            name: "OpenWhispererKitTests",
            dependencies: ["OpenWhispererKit"],
            path: "Tests/OpenWhispererKitTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Integration tests for the bash hooks (UserPromptSubmit for Claude/Codex,
        // PreInvocation for Antigravity CLI). Shells out to ../../hooks/*.sh in an isolated
        // temp HOME with a stubbed curl — the Swift port of the deleted pytest suite.
        // Run with: `swift run HookTests`.
        .executableTarget(
            name: "HookTests",
            dependencies: ["OpenWhispererKit"],
            path: "Tests/HookTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
