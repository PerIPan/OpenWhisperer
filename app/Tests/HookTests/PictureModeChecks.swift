import Foundation
import OpenWhispererKit

/// `--render-windows` and `--render-screenshots` draw the real views, and a view that opens is not
/// passive: it asks for the microphone, stores what it has read, fetches a voice's model. What keeps
/// the modes harmless is in the app's source only: the pictures look the same without it.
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
    let modes = ["WindowSnapshotMode.swift", "ScreenshotMode.swift"]
    guard let mode = code[modes[0]], let screenshots = code[modes[1]], let home = code["SnapshotHome.swift"],
          let enter = functionBody(named: "enter", in: home) else {
        return ["WindowSnapshotMode, ScreenshotMode or SnapshotHome.enter could not be read"]
    }

    // 1. The empty home folder comes first. The paths are worked out once, at the first read.
    let reads = ["StagedApp()", "ThemeManager.", "TranscriptionOverlay.", "ConfigManager.", "Paths.", "registerBundledFonts()"]
    for name in modes {
        guard let run = functionBody(named: "run", in: code[name] ?? ""), let entered = run.range(of: "SnapshotHome.enter(") else {
            failures.append("\(name): run must work in a home folder of its own (SnapshotHome.enter)")
            continue
        }
        for word in reads {
            if let use = run.range(of: word), use.lowerBound < entered.lowerBound {
                failures.append("\(name): run uses \(word) before SnapshotHome.enter: it can read and write the user's own settings")
            }
        }
        if (code[name] ?? "").range(of: #"\b(_?exit|abort|fatalError|terminate)\("#, options: .regularExpression) != nil {
            failures.append("\(name) ends the program itself: only SnapshotHome.end removes the home folder")
        }
    }
    if let standIn = enter.range(of: "guard Paths.useStandIn(home: folder) else {") {
        for word in reads where word != "Paths." {
            if let use = enter.range(of: word), use.lowerBound < standIn.lowerBound {
                failures.append("SnapshotHome.enter uses \(word) before Paths.useStandIn: it can read and write the user's own settings")
            }
        }
        if !enter[standIn.upperBound...].prefix(200).contains("home.end(") {
            failures.append("SnapshotHome.enter must end when the stand-in home folder is refused")
        }
    } else {
        failures.append("SnapshotHome.enter must turn the app's paths to its folder (guard Paths.useStandIn)")
    }
    if !enter.contains("let folder = FileManager.default.temporaryDirectory.appendingPathComponent(") {
        failures.append("SnapshotHome.enter must make its folder in the temporary folder: it is removed at the end")
    }
    // The whole list, so under no condition: a removal inside an `if` over three lines passed a
    // check that only looked for the line.
    if statements(of: "end", in: home) != [
        #"if let failure { FileHandle.standardError.write(Data("\(mode): \(failure)\n".utf8)) }"#,
        "try? FileManager.default.removeItem(at: folder)", "exit(code)",
    ] {
        failures.append("SnapshotHome.end must remove its folder, whatever happened, and then end the program")
    }
    let paths = code["Paths.swift"] ?? ""
    // The answer SnapshotHome.enter goes by: were the paths already worked out, to the user's files?
    if statements(of: "useStandIn", in: paths) != [
        "standInHome = home", #"return appSupport.path.hasPrefix(home.path + "/") && agentFiles.home.path == home.path"#,
    ] {
        failures.append("Paths.useStandIn must answer whether the settings and the agents' files are really in the stand-in: else a mode goes on with the user's own")
    }
    for line in ["if let standInHome { return standInHome.appendingPathComponent(", "AgentFiles(home: standInHome ??"]
    where !paths.contains(line) {
        failures.append("Paths must hold \"\(line)…\": without it the pictures' settings or agent files are the user's")
    }
    // Settings → Advanced has a row for the removed engines' files, which are not among the settings.
    if functionBody(named: "removedEnginesSize", in: code["ModelStorage.swift"] ?? "")?
        .trimmingCharacters(in: .whitespacesAndNewlines) != "OldVoiceFiles.size(home: Paths.agentFiles.home)" {
        failures.append("ModelStorage.removedEnginesSize must look in the home folder of Paths: else the pictures show the old files of whoever draws them")
    }
    for (name, text) in code {
        if name != "SnapshotHome.swift", name != "Paths.swift", text.contains("useStandIn(") {
            failures.append("\(name) calls Paths.useStandIn: only the pictures may, the app would forget every setting")
        }
        if !modes.contains(name), text.contains("SnapshotHome.enter(") {
            failures.append("\(name) calls SnapshotHome.enter: only the pictures may, the app would forget every setting")
        }
    }

    // 2. Nothing asks for a permission, starts or shows. The names must exist, or the check reads nothing.
    for line in ["AudioRecorder(skipPermissionCheck: true)", "AccessibilityManager(watches: false)"] where !mode.contains(line) {
        failures.append("WindowSnapshotMode must use \(line): else macOS asks for a permission, or the real one is drawn")
    }
    let pictures = modes + ["SnapshotHome.swift", "SnapshotDrawing.swift", "ScreenshotDrawing.swift"]
    let everything = code.filter { !pictures.contains($0.key) }.values.joined(separator: "\n")
    for word in ["startAll(", "prepareSTT(", "prepareVoice(", "startListening(", "makeKeyAndOrderFront(", "orderFrontRegardless(",
                 ".activate(", ".show("] {
        for name in pictures where code[name]?.contains(word) != false {
            failures.append("\(name) calls \(word)…): it must start and show nothing (or the file is gone)")
        }
        if !everything.contains(word) { failures.append("\(word)…) is nowhere in the app any more: name its successor in pictureModeFailures") }
    }
    // The screenshots have no objects of their own: those of StagedApp are the harmless ones.
    for word in ["AudioRecorder(", "AccessibilityManager(", "ServerManager(", "DictationManager(", "TTSHTTPServer("] where screenshots.contains(word) {
        failures.append("ScreenshotMode makes \(word)…): it must draw StagedApp's, which asks for nothing and starts nothing")
    }
    // The switches themselves, in files that have other work to do.
    let recorder = code["AudioRecorder.swift"] ?? ""
    let recorderInit = recorder.components(separatedBy: "init(skipPermissionCheck: Bool = false) {").last?
        .components(separatedBy: "func checkPermission(").first ?? ""
    if !recorderInit.contains("checksPermission = !skipPermissionCheck") || !comes("if checksPermission {", before: ["checkPermission()", "watchInput()"], in: recorderInit) {
        failures.append("AudioRecorder.init must neither ask nor watch the microphone when made with skipPermissionCheck")
    }
    if !comes("guard watches else { return }", before: ["AXIsProcessTrusted()", "startPolling()"], in: code["AccessibilityManager.swift"] ?? "") {
        failures.append("AccessibilityManager made with watches: false must return before it asks macOS: else the pictures show the grant of this Mac")
    }
    if !statements(of: "stage", in: code["ServerManager.swift"] ?? "").contains("isStaged = true") {
        failures.append("ServerManager.stage must set isStaged, which keeps probe off the network")
    }
    // In the app each of them would leave something out without a word: no question for the microphone
    // or for Accessibility, a server that is only said to run.
    for (name, text) in code where !pictures.contains(name) {
        for word in ["watches: false", "DictationManager(recorder:", "server.stage(", "serverManager.stage(", ".stage(translating: "] where text.contains(word) {
            failures.append("\(name) has \"\(word)\": only the picture modes may, it makes the app pretend")
        }
    }
    let check = functionBody(named: "checkPermission", in: recorder) ?? ""
    if let leave = check.range(of: "guard checksPermission else { return }"), let ask = check.range(of: "requestAccess(") {
        if ask.lowerBound < leave.lowerBound { failures.append("AudioRecorder.checkPermission asks before it looks whether it may") }
    } else {
        failures.append("AudioRecorder.checkPermission must return at once for a recorder made with skipPermissionCheck")
    }
    if functionBody(named: "probe", in: code["ServerManager.swift"] ?? "")?.contains("if isStaged { return answer(true) }") != true {
        failures.append("ServerManager.probe must not ask the network while the server is only staged")
    }

    // All three modes draw at two pixels per point, on a Mac with no display too. A window made before
    // the answer is given has asked already, and its text is blurred.
    let sharp = "SnapshotDrawing.actAsOnADisplay()"
    let firstWindow = ["OverlaySnapshotMode.swift": "TranscriptionOverlay.shared", modes[0]: "StagedApp()", modes[1]: "StagedApp()"]
    for (name, first) in firstWindow {
        let run = functionBody(named: "run", in: code[name] ?? "") ?? ""
        // A line of its own, under no condition: every brace before it is closed again.
        let before = run.range(of: sharp).map { run[..<$0.lowerBound] } ?? "{"
        if !comes(sharp, before: [first], in: run) || !statements(of: "run", in: code[name] ?? "").contains(sharp)
            || before.filter({ $0 == "{" }).count != before.filter({ $0 == "}" }).count {
            failures.append("\(name): run must call \(sharp) as a statement of its own, before \(first), or the texts are blurred on a Mac with no display")
        }
    }
    // Each mode draws a theme that follows the Mac twice, light and dark: the default does (2.3.0), and
    // drawn once, its pictures would show only the half this Mac is set to. The overlay's views ask the
    // app for the appearance, the windows are given theirs.
    for (name, line) in ["OverlaySnapshotMode.swift": "app.appearance = form.appearance",
                         modes[0]: "if let appearance = form.appearance { window.appearance = appearance }",
                         modes[1]: "NSApplication.shared.appearance = form.appearance"] {
        let run = functionBody(named: "run", in: code[name] ?? "") ?? ""
        if !comes("forms(of: theme) {", before: [line], in: run) {
            failures.append("\(name): run must go through WindowSnapshotMode.forms and hold \"\(line)\": else Auto Glass, the default, is drawn in one of its two looks only")
        }
    }
    // And each mode looks at what its windows were really told, then ends with an error. The windows' own
    // faults are asked for by both modes that draw them.
    let looks = "SnapshotDrawing.blur(of:"
    for (name, asker) in ["OverlaySnapshotMode.swift": "run", modes[0]: "faults", modes[1]: "run"]
    where functionBody(named: asker, in: code[name] ?? "")?.contains(looks) != true {
        failures.append("\(name): \(asker) must ask \(looks)…) of each picture: no size shows a blurred text")
    }
    for (name, text) in code where firstWindow[name] == nil && text.contains(sharp) {
        failures.append("\(name) calls \(sharp): only the picture modes may, on a display the answer is the display's")
    }
    let drawing = code["SnapshotDrawing.swift"] ?? ""
    if statements(of: "actAsOnADisplay", in: drawing) != [
        "let pixels: @convention(block) (NSWindow) -> CGFloat = { _ in scale }",
        "answer(#selector(getter: NSWindow.backingScaleFactor), pixels)",
    ] {
        failures.append("SnapshotDrawing.actAsOnADisplay must answer every window's backingScaleFactor with the pictures' own scale")
    }

    // A message in the overlay's pictures is one the app shows: a refusal of the Kit, or the overlay's own words.
    let overlayWords = code["TranscriptionOverlay.swift"] ?? ""
    let messages = captures(#"\bmessage: (.+?)(?:, messageIsError: true)?\)?,?\n"#, in: code["OverlaySnapshotMode.swift"] ?? "").map { $0[0] }
    if messages.isEmpty { failures.append("OverlaySnapshotMode.swift stages no message") }
    for message in messages where !message.hasPrefix("DeliveryRefusal.") && !overlayWords.contains("?? " + message) {
        failures.append("OverlaySnapshotMode.swift stages a message the overlay never shows: \(message)")
    }

    // The number of overlay pictures, where it is written.
    let scenes = (code["OverlaySnapshotMode.swift"] ?? "").components(separatedBy: "Scene(name: \"").count - 1
    for (file, words) in ["README.md": "draws the overlay in \(scenes) states", "AGENTS.md": "builds the real window for \(scenes) scenes"]
    where (try? String(contentsOf: Hook.repoRoot.appendingPathComponent(file), encoding: .utf8))?.contains(words) != true {
        failures.append("\(file) must say how many pictures --render-overlay draws: \"\(words)\"")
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
    // Every tab is in the README's pictures, by its own name.
    let tabs = (code["Settings/SettingsTab.swift"] ?? "").components(separatedBy: "\n")
        .first { $0.trimmingCharacters(in: .whitespaces).hasPrefix("case ") && !$0.contains(":") }?
        .replacingOccurrences(of: "case ", with: "").components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
    if tabs.count < 2 { failures.append("the names of the Settings tabs could not be read from SettingsTab.swift") }
    for tab in tabs where !screenshots.contains("return .\(tab)") {
        failures.append("--render-screenshots does not draw the Settings tab \"\(tab)\": add it to ScreenshotMode.Shot")
    }
    // Through 2.3.0 all light pictures came first: the dark `agents` then had Integrations open, from the
    // light `integrations`, and the dark `dictation` had the overlay off, from the light `overlay`.
    if !comes("for shot in Shot.allCases {", before: ["for form in WindowSnapshotMode.forms(of: theme) {", ".stage(overlay"], in: screenshots) {
        failures.append("ScreenshotMode must draw light and dark of one picture before the next one, and the overlay last: else the dark ones show what the light ones left behind")
    }
    return failures + screenshotScriptFailures()
}

/// The lines of the first `func name(`, without the empty ones.
private func statements(of name: String, in code: String) -> [String] {
    (functionBody(named: name, in: code) ?? "").components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

/// `first` is in `code`, and so is each of `others`, only after it.
private func comes(_ first: String, before others: [String], in code: String) -> Bool {
    guard let place = code.range(of: first) else { return false }
    return others.allSatisfy { other in code.range(of: other).map { $0.lowerBound > place.lowerBound } ?? false }
}

/// `scripts/screenshots.sh` writes into the folder it is given, and never into the app's settings,
/// however that folder is named. It takes every theme of the app and no other name. Run in a home
/// folder of the test's own, with a `swift` that only says it was called: a refused folder or theme
/// must be refused before anything is built or made.
private func screenshotScriptFailures() -> [String] {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent("owshots-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: base) }
    let settings = base.appendingPathComponent("Library/Application Support/OpenWhisperer")
    let tools = base.appendingPathComponent("tools")
    let link = base.appendingPathComponent("pictures-link")
    do {
        for folder in [settings, tools] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        try "#!/bin/bash\necho swift was called >&2\nexit 99\n"
            .write(to: tools.appendingPathComponent("swift"), atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tools.appendingPathComponent("swift").path)
        try fm.createSymbolicLink(at: link, withDestinationURL: settings)
    } catch {
        return ["screenshots.sh could not be tried: \(error)"]
    }

    func run(_ folder: String, theme: String? = nil) -> (exit: Int32, said: String) {
        let process = Process(), said = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [Hook.repoRoot.appendingPathComponent("scripts/screenshots.sh").path, folder] + (theme.map { [$0] } ?? [])
        process.currentDirectoryURL = base
        process.environment = ["HOME": base.path, "PATH": "\(tools.path):/usr/bin:/bin", "SDKROOT": "/none", "TMPDIR": base.path]
        process.standardOutput = said
        process.standardError = said
        do { try process.run() } catch { return (-1, "\(error)") }
        let text = String(decoding: said.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, text)
    }

    var failures: [String] = []
    for folder in [settings.path, settings.path + "/", settings.path + "/new/pictures", settings.path.uppercased(), link.path,
                   link.path + "/new", "Library/Application Support/OpenWhisperer/new", "\(base.path)/none/../Library/Application Support/OpenWhisperer"] {
        let answer = run(folder)
        if answer.exit != 1 || answer.said.contains("swift was called") {
            failures.append("screenshots.sh must refuse \(folder), which leads to the settings folder; exit \(answer.exit): \(answer.said)")
        }
    }
    if let left = try? fm.contentsOfDirectory(atPath: settings.path), !left.isEmpty {
        failures.append("screenshots.sh left \(left) in the settings folder")
    }
    let pictures = base.appendingPathComponent("pictures")
    let answer = run(pictures.path)
    if answer.exit != 99 || !answer.said.contains("swift was called") {
        failures.append("screenshots.sh must take a folder outside the settings; exit \(answer.exit): \(answer.said)")
    }

    // The app takes its default for a name it does not know: the pictures would be of another theme.
    for theme in OWTheme.allCases {
        let answer = run(pictures.path, theme: theme.rawValue)
        if answer.exit != 99 || !answer.said.contains("swift was called") {
            failures.append("screenshots.sh must take the app's theme \(theme.rawValue); exit \(answer.exit): \(answer.said)")
        }
    }
    for name in ["nosuch", "LightGlass", "light.lass", "glass", "lightglass darkglass", "case", "-x"] {
        let answer = run(pictures.path, theme: name)
        let said = "screenshots.sh: there is no theme \"\(name)\"; choose one of: "
            + OWTheme.allCases.map(\.rawValue).joined(separator: " ") + "\n"
        if answer.exit != 1 || answer.said != said {
            failures.append("screenshots.sh must refuse the theme \"\(name)\" with one line that names the app's own, before it builds; exit \(answer.exit): \(answer.said)")
        }
    }
    if fm.fileExists(atPath: pictures.path) {
        failures.append("screenshots.sh must make no folder for the pictures before the app draws them")
    }
    return failures
}
