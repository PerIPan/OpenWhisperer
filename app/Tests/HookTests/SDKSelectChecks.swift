import Foundation

/// `app/sdk-select.sh`: which macOS SDK `build-dmg.sh` builds with.
///
/// Since the Command Line Tools update of 15 Nov 2026 their default SDK (27.2) makes SwiftUI's
/// `@State` a macro whose plugin (SwiftUIMacros) they don't ship, so the app target failed to
/// build. The helper picks the newest SDK below 27 — only on the Command Line Tools, only when
/// the plugin is missing, never over a caller's SDKROOT. Run against fake developer folders, so
/// it needs neither Xcode nor a particular CLT install.
func sdkSelectFailures() -> [String] {
    var failures: [String] = []
    let fm = FileManager.default
    let helper = Hook.repoRoot.appendingPathComponent("app/sdk-select.sh").path
    let base = fm.temporaryDirectory.appendingPathComponent("owsdk-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: base) }

    struct Run { let exit: Int32; let out: String; let err: String }
    func bash(_ script: String, _ args: [String], env: [String: String] = [:]) -> Run {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", script, "_", helper] + args
        p.environment = ["PATH": "/usr/bin:/bin"].merging(env) { $1 }
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return Run(exit: -1, out: "", err: "\(error)") }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        let e = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return Run(exit: p.terminationStatus,
                   out: String(decoding: o, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
                   err: String(decoding: e, as: UTF8.self))
    }
    func pick(_ dev: URL, _ sdk: URL) -> Run { pick(dev.path, sdk) }
    func pick(_ dev: String, _ sdk: URL) -> Run {
        bash(#". "$1"; ow_pick_sdkroot "$2" "$3""#, [dev, sdk.path])
    }

    /// A developer folder with real SDK folders for `versions` and the `MacOSX.sdk` link the
    /// Command Line Tools point their default at.
    func devDir(_ name: String, versions: [String], defaultVersion: String) -> (dev: URL, sdk: URL) {
        let dev = base.appendingPathComponent(name)
        let sdks = dev.appendingPathComponent("SDKs")
        for v in versions {
            let sdk = sdks.appendingPathComponent("MacOSX\(v).sdk")
            try? fm.createDirectory(at: sdk, withIntermediateDirectories: true)
            let plist = """
                <?xml version="1.0" encoding="UTF-8"?>
                <plist version="1.0"><dict><key>Version</key><string>\(v)</string></dict></plist>
                """
            try? plist.write(to: sdk.appendingPathComponent("SDKSettings.plist"), atomically: true, encoding: .utf8)
        }
        let link = sdks.appendingPathComponent("MacOSX.sdk")
        try? fm.createSymbolicLink(atPath: link.path, withDestinationPath: "MacOSX\(defaultVersion).sdk")
        return (dev, link)
    }
    func addPlugin(_ dir: URL) {
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fm.createFile(atPath: dir.appendingPathComponent("libSwiftUIMacros.dylib").path, contents: Data())
    }

    // Command Line Tools, default 27.2, no plugin: the newest below 27 by version. String order
    // would put 26.9 after 26.10; a link to an older SDK (MacOSX26.sdk style) doesn't win.
    let clt = devDir("a/CommandLineTools", versions: ["27.2", "26.9", "26.10", "25.0"], defaultVersion: "27.2")
    try? fm.createSymbolicLink(atPath: clt.dev.appendingPathComponent("SDKs/MacOSX26.sdk").path,
                               withDestinationPath: "MacOSX26.9.sdk")
    var r = pick(clt.dev, clt.sdk)
    let want = clt.dev.appendingPathComponent("SDKs/MacOSX26.10.sdk").path
    if r.exit != 0 || r.out != want {
        failures.append("sdk-select: CLT without the plugin should pick MacOSX26.10.sdk, got exit \(r.exit) '\(r.out)' \(r.err)")
    }
    // The same folder given with a trailing slash, as DEVELOPER_DIR may be.
    r = pick(clt.dev.path + "/", clt.sdk)
    if r.out != want { failures.append("sdk-select: a trailing slash on the developer dir changed the pick: '\(r.out)'") }

    // The plugin present in any folder the Swift driver searches: nothing changes.
    for sub in ["usr/lib/swift/host/plugins", "usr/local/lib/swift/host/plugins"] {
        let withPlugin = devDir("p-\(sub.count)/CommandLineTools", versions: ["27.2", "26.5"], defaultVersion: "27.2")
        addPlugin(withPlugin.dev.appendingPathComponent(sub))
        r = pick(withPlugin.dev, withPlugin.sdk)
        if r.exit != 0 || !r.out.isEmpty {
            failures.append("sdk-select: plugin in \(sub) should leave the SDK alone, got exit \(r.exit) '\(r.out)'")
        }
    }
    // …and in the two platform folders the driver also searches (`-external-plugin-path`):
    // <sdk>/../../../Developer/usr{,/local}/lib/swift/host/plugins, i.e. beside the
    // developer folder. A future CLT that ships the plugin there must not be forced below 27.
    for sub in ["Developer/usr/lib/swift/host/plugins", "Developer/usr/local/lib/swift/host/plugins"] {
        let withPlugin = devDir("q-\(sub.count)/CommandLineTools", versions: ["27.2", "26.5"], defaultVersion: "27.2")
        addPlugin(withPlugin.dev.deletingLastPathComponent().appendingPathComponent(sub))
        r = pick(withPlugin.dev, withPlugin.sdk)
        if r.exit != 0 || !r.out.isEmpty {
            failures.append("sdk-select: plugin in the platform folder \(sub) should leave the SDK alone, got exit \(r.exit) '\(r.out)'")
        }
    }

    // Full Xcode: never touched, plugin or not.
    let xcode = devDir("Xcode.app/Contents/Developer", versions: ["27.2", "26.5"], defaultVersion: "27.2")
    r = pick(xcode.dev, xcode.sdk)
    if r.exit != 0 || !r.out.isEmpty { failures.append("sdk-select: full Xcode should be left alone, got '\(r.out)'") }

    // A default SDK below 27 builds fine: nothing changes.
    let old = devDir("b/CommandLineTools", versions: ["26.5", "26.2"], defaultVersion: "26.5")
    r = pick(old.dev, old.sdk)
    if r.exit != 0 || !r.out.isEmpty { failures.append("sdk-select: a default SDK below 27 should be left alone, got '\(r.out)'") }

    // No SDK below 27 installed: stop, and name the missing plugin.
    let none = devDir("c/CommandLineTools", versions: ["27.2", "27.0"], defaultVersion: "27.2")
    r = pick(none.dev, none.sdk)
    if r.exit == 0 || !r.out.isEmpty || !r.err.contains("SwiftUIMacros") {
        failures.append("sdk-select: no SDK below 27 should fail naming SwiftUIMacros, got exit \(r.exit) '\(r.out)' \(r.err)")
    }

    // The wrapper build-dmg.sh calls, with a stub `xcrun` naming the fake default SDK: it
    // exports the pick and says so in one line, but never overrides a caller's SDKROOT.
    let bin = base.appendingPathComponent("bin")
    try? fm.createDirectory(at: bin, withIntermediateDirectories: true)
    let xcrun = bin.appendingPathComponent("xcrun")
    try? "#!/bin/bash\necho '\(clt.sdk.path)'\n".write(to: xcrun, atomically: true, encoding: .utf8)
    try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: xcrun.path)
    let use = #". "$1"; ow_use_buildable_sdk; echo "SDKROOT=$SDKROOT""#
    r = bash(use, [], env: ["PATH": "\(bin.path):/usr/bin:/bin", "DEVELOPER_DIR": clt.dev.path])
    let lines = r.out.components(separatedBy: "\n")
    if r.exit != 0 || lines.count != 2 || !lines[0].hasPrefix("Using MacOSX26.10.sdk: ")
        || lines[1] != "SDKROOT=\(want)" {
        failures.append("sdk-select: ow_use_buildable_sdk should export MacOSX26.10.sdk and say so once, got exit \(r.exit) '\(r.out)'")
    }
    r = bash(use, [], env: ["PATH": "\(bin.path):/usr/bin:/bin", "DEVELOPER_DIR": clt.dev.path,
                            "SDKROOT": "/caller/choice.sdk"])
    if r.exit != 0 || r.out != "SDKROOT=/caller/choice.sdk" {
        failures.append("sdk-select: a caller's SDKROOT was changed or reported: exit \(r.exit) '\(r.out)'")
    }

    // build-dmg.sh must use it before compiling.
    let dmg = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("app/build-dmg.sh"), encoding: .utf8)) ?? ""
    if let use = dmg.range(of: "ow_use_buildable_sdk || exit 1"),
       let build = dmg.range(of: "swift build -c release") {
        if use.lowerBound > build.lowerBound { failures.append("build-dmg.sh picks the SDK after `swift build`") }
    } else {
        failures.append("build-dmg.sh doesn't call ow_use_buildable_sdk before `swift build`")
    }

    return failures
}
