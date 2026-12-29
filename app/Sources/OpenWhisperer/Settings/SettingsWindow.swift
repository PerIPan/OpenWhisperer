import AppKit
import OpenWhispererKit
import SwiftUI

/// Owns which tab is showing. Lives outside the SwiftUI view so re-opening an
/// already-open window can still switch tabs (a `@State` in the view could not).
final class SettingsSelection: ObservableObject {
    @Published var tab: SettingsTab
    init(tab: SettingsTab) { self.tab = tab }
}

/// Hosts `SettingsView` in a standalone titled window.
///
/// Deliberately NOT a SwiftUI `Settings` scene: that scene's `TabView` draws a system
/// toolbar strip we can't recolor, and presenting it from an `LSUIElement` app has
/// known activation quirks. A plain `NSWindow` (the pattern already proven by
/// `VocabularyWindow` / `InstructionWindow`) gives full control of the chrome.
final class SettingsWindow: NSObject, NSWindowDelegate {
    /// The single live instance (the window is a singleton — reopening re-fronts it).
    private static var shared: SettingsWindow?

    private var window: NSWindow?
    private var selection: SettingsSelection?

    /// For Settings… in the menu, Command-comma, and the app opened again: on the tab with the way
    /// out when something needs the user, else where the user left an open window. Through 2.2.1
    /// that window went back to Dictation each time.
    static func show(appDelegate: AppDelegate) {
        let first = AttentionItem.current(dictation: appDelegate.dictationManager, server: appDelegate.serverManager,
                                          accessibility: appDelegate.accessibilityManager).first
        show(tab: first?.settingsTab, appDelegate: appDelegate)
    }

    /// Open (or re-front) the Settings window on `tab`. Nil keeps the tab of an open window, and is
    /// the first tab, Dictation, in a new one.
    static func show(tab: SettingsTab?, appDelegate: AppDelegate) {
        DispatchQueue.main.async {
            // Already open: re-front AND honor the requested tab (an early return that
            // ignored `tab` would silently break "a missing grant lands you on General").
            if let existing = shared, let w = existing.window {
                if let tab { existing.selection?.tab = tab }
                w.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                return
            }

            let owner = SettingsWindow()
            shared = owner

            let selection = SettingsSelection(tab: tab ?? .dictation)
            owner.selection = selection

            let w = make(selection, server: appDelegate.serverManager, dictation: appDelegate.dictationManager,
                         accessibility: appDelegate.accessibilityManager)
            w.delegate = owner
            w.center()
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)

            owner.window = w
        }
    }

    /// The window, not yet on screen. `scrolls` is false for a picture of the whole tab.
    static func make(_ selection: SettingsSelection, server: ServerManager, dictation: DictationManager,
                     accessibility: AccessibilityManager, scrolls: Bool = true) -> NSWindow {
        let root = SettingsView(scrolls: scrolls)
            .environmentObject(selection)
            .environmentObject(server)
            .environmentObject(dictation)
            .environmentObject(accessibility)

        // NSHostingController propagates SwiftUI's intrinsic size as the window's
        // content size, so switching tabs resizes the window to fit each tab.
        let controller = NSHostingController(rootView: AnyView(root.owWindowBackdrop()))
        let w = NSWindow(contentViewController: controller)
        w.title = "Open Whisperer Settings"
        w.styleMask = [.titled, .closable]   // fixed size: no .resizable
        w.isReleasedWhenClosed = false
        ThemeManager.style(w)
        return w
    }

    func windowWillClose(_ notification: Notification) {
        SettingsWindow.shared = nil
        window = nil
        selection = nil
    }
}
