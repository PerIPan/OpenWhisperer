import AppKit
import OpenWhispererKit

/// The empty home folder that the modes which draw the app's windows work in (`--render-windows`,
/// `--render-screenshots`), removed at the end.
///
/// A tab that opens is not a passive thing: it checks the microphone's permission, which asks for
/// it the first time; it stores what it has just read; a chosen voice starts the download of its
/// model, a stored Hands-Free opens the microphone. So every setting and every agent's file is read
/// and written here, for the whole life of the process.
struct SnapshotHome {
    private let mode: String
    private let folder: URL

    /// Make the folder, with the stored theme and `settings` (file name, content) in it, turn every
    /// path of the app to it, and load the app's fonts and logo. Ends the program when it cannot:
    /// nothing is ever drawn from the user's own settings.
    @MainActor
    static func enter(mode: String, settings: [String: String]) -> SnapshotHome {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ow-pictures-\(UUID().uuidString)")
        let home = SnapshotHome(mode: mode, folder: folder)
        do {
            try home.furnish(with: settings)
        } catch {
            home.end("cannot make a folder to work in: \(error.localizedDescription)", code: 1)
        }
        guard Paths.useStandIn(home: folder) else {
            home.end("a setting was read too early; nothing is drawn, so that none is changed", code: 1)
        }

        registerBundledFonts()
        if let missing = OWFont.missingNote { home.end(missing, code: 1) }
        NSApplication.shared.setActivationPolicy(.accessory)
        // Without a login session macOS hands out an empty icon; the logo is in Settings.
        if let logo = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:)) {
            NSApplication.shared.applicationIconImage = logo
        }
        return home
    }

    /// Remove the folder and end the program.
    func end(_ failure: String? = nil, code: Int32) -> Never {
        if let failure { FileHandle.standardError.write(Data("\(mode): \(failure)\n".utf8)) }
        try? FileManager.default.removeItem(at: folder)
        exit(code)
    }

    private func furnish(with files: [String: String]) throws {
        let settings = folder.appendingPathComponent("Library/Application Support/OpenWhisperer")
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let theme = Paths.settingsFolder.appendingPathComponent("ui_theme")
        if FileManager.default.fileExists(atPath: theme.path) {
            try FileManager.default.copyItem(at: theme, to: settings.appendingPathComponent("ui_theme"))
        }
        for (name, value) in files {
            try value.write(to: settings.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }
}
