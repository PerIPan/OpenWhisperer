import AppKit
import SwiftUI

/// The shortcuts of the app's windows: Command-W closes the one in front, Command-comma opens
/// Settings. The app has no menu bar of its own on screen (`LSUIElement`), but its main menu is there
/// and gets the keys while one of its windows has the keyboard. Command-Q is the system's.
///
/// Through 2.2.1 Command-comma worked with the menu of the menubar icon open only, and Command-W
/// not at all.
struct AppCommands: Commands {
    let openSettings: () -> Void

    var body: some Commands {
        // Both in the app's own menu. With a File menu, the usual place for Close, AppKit adds "Close
        // All" (Option-Command-W) by itself, and whether that takes the overlay too is not known.
        CommandGroup(replacing: .appSettings) {
            Button("Settings…", action: openSettings)
                .keyboardShortcut(",", modifiers: .command)
            // As if its red button were clicked, so a window's own ending runs too (first-run setup
            // is over with it). The overlay never has the keyboard, so it is never the one closed.
            Button("Close") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
        }
    }
}
