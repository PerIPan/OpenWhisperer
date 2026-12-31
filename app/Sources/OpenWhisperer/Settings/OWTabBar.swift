import AppKit
import SwiftUI

/// The branded tab strip for the Settings window.
///
/// Deliberately NOT the native `Settings`-scene `TabView`: that renders a system
/// AppKit toolbar strip whose background/tint cannot be recolored on any macOS
/// version, which would leave a gray band above our own ground. Drawing our own
/// keeps the window one continuous surface.
///
/// Layout: the named tabs fill from the left, then the version string, then General
/// pinned right as the app logo.
struct OWTabBar: View {
    @Binding var selection: SettingsTab
    /// Badges the General (logo) tab — the only in-window signal that something needs the
    /// user (`AttentionItem`) when you're not already looking at General.
    var needsAttention: Bool = false

    private var namedTabs: [SettingsTab] { SettingsTab.allCases.filter { !$0.usesAppLogo } }
    private var logoTab: SettingsTab? { SettingsTab.allCases.first { $0.usesAppLogo } }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(namedTabs) { tab in
                OWTabButton(tab: tab, isSelected: selection == tab) { selection = tab }
            }

            // Version lives in General's About card, not here — in the strip it read
            // as a fifth, disabled tab.
            Spacer(minLength: 12)

            if let logoTab {
                OWTabButton(tab: logoTab,
                            isSelected: selection == logoTab,
                            needsAttention: needsAttention) { selection = logoTab }
                    .frame(width: 64)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
        // Hairline seam so the bar reads as chrome, behind the tabs: in a theme of lines the selected
        // one draws over it. (The system focus ring is suppressed below: it drew as a blue band
        // across the bar.)
        .background(alignment: .bottom) {
            Rectangle().fill(OWColor.line).frame(height: 1)
        }
        .owTopStrip()
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand { direction in
            let all = SettingsTab.allCases
            guard let i = all.firstIndex(of: selection) else { return }
            switch direction {
            case .left:  if i > 0 { selection = all[i - 1] }
            case .right: if i < all.count - 1 { selection = all[i + 1] }
            default: break
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }
}

private struct OWTabButton: View {
    let tab: SettingsTab
    let isSelected: Bool
    var needsAttention: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    /// Every tab's label occupies the same height so the selected gold pill is uniform
    /// (a 26pt logo next to a 15pt symbol + 11pt text otherwise leaves the logo pill short).
    private static let labelHeight: CGFloat = 35

    var body: some View {
        let lines = ThemeManager.drawsLines
        let text = lines ? (isSelected || isHovered ? OWColor.ink : OWColor.inkSoft)
            : (isSelected ? OWColor.onAccent : OWColor.inkSoft)
        let pill: Color = lines ? .clear : (isSelected ? OWColor.accent : (isHovered ? OWColor.pillFill : .clear))
        Button(action: action) {
            VStack(spacing: 3) {
                if tab.usesAppLogo, let icon = NSApp.applicationIconImage {
                    OWAppLogo(icon: icon, side: 24)
                        .overlay(alignment: .topTrailing) {
                            if needsAttention {
                                Circle()
                                    .fill(OWColor.warn)
                                    .frame(width: 8, height: 8)
                                    .overlay(Circle().stroke(lines ? OWColor.pillFill : OWColor.page, lineWidth: 1.5))
                                    .offset(x: 3, y: -2)
                            }
                        }
                } else {
                    Image(systemName: tab.icon)
                        .font(.system(size: 15, weight: .regular))
                        .frame(height: lines ? 17 : nil)   // one height, so that the words are level
                    Text(tab.title)
                        .font(OWFont.body(11))
                }
            }
            .frame(height: Self.labelHeight)
            .foregroundColor(text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(pill))
            // Down to the edge of the strip, over its line: the strip is padded 6 pt below the tabs.
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(lines && isSelected ? OWColor.accentDeep : .clear)
                    .frame(height: 2)
                    .padding(.horizontal, 12)
                    .offset(y: 6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) { isHovered = hovering }
        }
        .help(tab.title)
        .accessibilityLabel(needsAttention ? "\(tab.title), needs attention" : tab.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
