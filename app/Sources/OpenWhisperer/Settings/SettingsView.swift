import OpenWhispererKit
import SwiftUI

/// Root of the branded Settings window: our own tab bar over the selected tab's body.
/// Fixed width; each tab reports its own height and the hosting window resizes to fit.
struct SettingsView: View {
    @EnvironmentObject var serverManager: ServerManager
    @EnvironmentObject var dictationManager: DictationManager
    @EnvironmentObject var accessibilityManager: AccessibilityManager
    /// Fixed content size (the window is not user-resizable). The height is explicit
    /// rather than derived from each tab: sizing to content clipped the tallest tab
    /// (Dictation) and made the window jump on every switch. With a fixed height the
    /// ScrollView below has an unambiguous ideal size, so nothing is ever cut off.
    static let contentWidth: CGFloat = 440
    static let contentHeight: CGFloat = 620

    /// Owned by `SettingsWindow` so re-opening can switch tabs on a live window.
    @EnvironmentObject var selection: SettingsSelection
    /// False only for a picture: the tab at its full height, so that nothing is below the fold.
    var scrolls = true

    var body: some View {
        VStack(spacing: 0) {
            OWTabBar(selection: $selection.tab, needsAttention: needsAttention)
                .zIndex(1)   // in a theme of lines the first section's line falls on the bar's own

            if scrolls {
                ScrollView { tab }
                    .frame(width: Self.contentWidth, height: Self.contentHeight)
            } else {
                tab.fixedSize(horizontal: false, vertical: true)   // the height it takes in a ScrollView
            }
        }
        .frame(width: Self.contentWidth)
    }

    private var tab: some View {
        Group {
            switch selection.tab {
            case .general:   GeneralTab()
            case .dictation: DictationTab()
            case .voice:     VoiceTab()
            case .agents:    AgentsTab()
            case .advanced:  AdvancedTab()
            }
        }
        // A theme of lines draws from edge to edge: its sections bring their own margins.
        .padding(ThemeManager.drawsLines ? 0 : 18)
        .frame(width: Self.contentWidth, alignment: .topLeading)
    }

    /// General says what is wrong — badges its (logo) tab from anywhere.
    private var needsAttention: Bool {
        AttentionItem.current(dictation: dictationManager, server: serverManager, accessibility: accessibilityManager)
            .contains(where: \.isShownInGeneral)
    }
}
