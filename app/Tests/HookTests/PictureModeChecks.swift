import Foundation

/// `--render-windows` draws the real views, and a view that opens is not passive: it asks for the
/// microphone, stores what it has read, fetches a voice's model. What keeps the mode harmless is in
/// the app's source only: the pictures look the same without it.
func pictureModeFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer")
    guard let names = FileManager.default.enumerator(atPath: sources.path)?.allObjects as? [String] else {
        return ["app/Sources/OpenWhisperer could not be listed at \(sources.path)"]
    }
    var code: [String: String] = [:]
    for name in names where name.hasSuffix(".swift") {
        code[name] = (try? String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)).map(swiftCodeOnly)
    }
    guard let mode = code["WindowSnapshotMode.swift"], let run = functionBody(named: "run", in: mode) else {
        return ["WindowSnapshotMode.run could not be read"]
    }

    // 1. The empty home folder comes first. The paths are worked out once, at the first read.
    if let standIn = run.range(of: "guard Paths.useStandIn(home: home) else {") {
        for word in ["StagedApp()", "ThemeManager.", "registerBundledFonts()"] {
            if let use = run.range(of: word), use.lowerBound < standIn.lowerBound {
                failures.append("WindowSnapshotMode.run uses \(word) before Paths.useStandIn: it can read and write the user's own settings")
            }
        }
        if !run[standIn.upperBound...].prefix(200).contains("end(") {
            failures.append("WindowSnapshotMode.run must end when the stand-in home folder is refused")
        }
    } else {
        failures.append("WindowSnapshotMode.run must work in a home folder of its own (guard Paths.useStandIn)")
    }
    let paths = code["Paths.swift"] ?? ""
    for line in ["if let standInHome { return standInHome.appendingPathComponent(", "AgentFiles(home: standInHome ??"]
    where !paths.contains(line) {
        failures.append("Paths must hold \"\(line)…\": without it the pictures' settings or agent files are the user's")
    }
    for (name, text) in code where name != "WindowSnapshotMode.swift" && name != "Paths.swift" && text.contains("useStandIn(") {
        failures.append("\(name) calls Paths.useStandIn — only the pictures may: the app would forget every setting")
    }

    // 2. Nothing asks for a permission, starts or shows. The names must exist, or the check reads nothing.
    for line in ["AudioRecorder(skipPermissionCheck: true)", "AccessibilityManager(watches: false)"] where !mode.contains(line) {
        failures.append("WindowSnapshotMode must use \(line): else macOS asks for a permission, or the real one is drawn")
    }
    let everything = code.filter { $0.key != "WindowSnapshotMode.swift" }.values.joined(separator: "\n")
    for word in ["startAll(", "prepareSTT(", "prepareVoice(", "startListening(", "makeKeyAndOrderFront(", ".activate(", ".show("] {
        if mode.contains(word) { failures.append("WindowSnapshotMode calls \(word)…): it must start and show nothing") }
        if !everything.contains(word) { failures.append("\(word)…) is nowhere in the app any more: name its successor in pictureModeFailures") }
    }
    let check = functionBody(named: "checkPermission", in: code["AudioRecorder.swift"] ?? "") ?? ""
    if let leave = check.range(of: "guard checksPermission else { return }"), let ask = check.range(of: "requestAccess(") {
        if ask.lowerBound < leave.lowerBound { failures.append("AudioRecorder.checkPermission asks before it looks whether it may") }
    } else {
        failures.append("AudioRecorder.checkPermission must return at once for a recorder made with skipPermissionCheck")
    }
    if functionBody(named: "probe", in: code["ServerManager.swift"] ?? "")?.contains("if isStaged { return answer(true) }") != true {
        failures.append("ServerManager.probe must not ask the network while the server is only staged")
    }

    // 3. Every window the app makes is in the pictures.
    let made = code.values.reduce(0) { $0 + $1.components(separatedBy: " NSWindow(").count - 1 }
    let drawn = mode.components(separatedBy: ".make(").count - 1 - (mode.components(separatedBy: "scene.make(").count - 1)
    if made == 0 || made != drawn {
        failures.append("the app makes \(made) titled windows and --render-windows draws \(drawn): add the missing one to StagedApp.scenes")
    }
    for list in ["for tab in SettingsTab.allCases {", "for pane in FirstRunPane.allCases {"] where !mode.contains(list) {
        failures.append("WindowSnapshotMode must have \"\(list)\", so that a new tab or pane is in the pictures")
    }
    return failures
}
