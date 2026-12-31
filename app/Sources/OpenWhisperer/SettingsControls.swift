import AppKit
import SwiftUI
import OpenWhispererKit

// Shared branded ("OW") controls used by the Settings tabs.
// Extracted verbatim from MenuBarView.swift (2026-07-20) so the tabbed
// Settings window and any other view share one copy. Design tokens
// (OWColor, OWFont) live in Theme.swift.

// MARK: - OWCard (rounded card container)

struct OWCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            // Every card as wide as the tab, whatever it holds.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(ThemeManager.drawsLines ? OWLines.section
                                             : EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
            .background(OWCardFace())
    }
}

// MARK: - OWAppLogo

/// The logo: the four diamonds of the app's icon, without its white tile (the owner, 31 Dec 2026).
/// `side` is the room it takes.
struct OWAppLogo: View {
    let side: CGFloat
    /// One colour for all four, in four strengths: on the gold behind the selected tab the diamonds' own gold
    /// can't be seen (1.0 to 1.4:1).
    var tint: Color?
    /// In hundredths of the mark's own width.
    private static let squares: [(x: CGFloat, y: CGFloat, colour: UInt32, strength: Double)] = [
        (50, 25, 0xD8C8AF, 0.6), (25, 50, 0xC3A67C, 1), (75, 50, 0xD1BB9B, 0.75), (50, 75, 0xCAB18D, 0.88),
    ]

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                let square = Self.squares[i]
                RoundedRectangle(cornerRadius: side * 0.05)
                    .fill(tint?.opacity(square.strength) ?? .ow(square.colour, square.colour))
                    .frame(width: side * 0.32, height: side * 0.32)
                    .rotationEffect(.degrees(45))
                    .offset(x: side * (square.x - 50) / 100, y: side * (square.y - 50) / 100)
            }
        }
        .frame(width: side, height: side)
    }
}

// MARK: - OWSymbol

/// A symbol of the app: one of SF Symbols, or the agents' >|.
struct OWSymbol: View {
    /// The one place that says what the agents' symbol is. "chevron.right.to.line" here brings Apple's back,
    /// which has no gap: its tip touches the line, and at this size the two read as a mirrored K.
    static let agents = ">|"
    let name: String
    let size: CGFloat
    let weight: Font.Weight

    /// The line beside Apple's chevron, in parts of the symbol's size: as thick and as high as the chevron is
    /// drawn, and as far from its tip as makes 2 to 2.5 pt with the chevron's own empty side.
    private var line: (width: CGFloat, height: CGFloat, gap: CGFloat) {
        weight == .semibold ? (0.13, 0.88, 0.14) : (0.09, 0.85, 0.07)
    }

    var body: some View {
        if name == ">|" {
            HStack(spacing: size * line.gap) {
                Image(systemName: "chevron.right")
                // A drawn line, not a filled capsule: SwiftUI gives a view whole pixels, which made the
                // capsule 1 pt wide in one place and 1.5 pt in another.
                Upright(length: size * (line.height - line.width))
                    .stroke(style: StrokeStyle(lineWidth: size * line.width, lineCap: .round))
                    .frame(width: size * line.width)   // as high as the chevron's place, so that both have one middle
            }
            .fixedSize()
            .font(.system(size: size, weight: weight))
            // As much room at both sides as Apple's symbols have, or the pair stands right of the middle.
            .padding(.leading, size * -0.065)
            .padding(.trailing, size * 0.125)
            .accessibilityHidden(true)   // VoiceOver would say "Forward"; what it stands for is written beside it
        } else {
            Image(systemName: name).font(.system(size: size, weight: weight))
        }
    }

    private struct Upright: Shape {
        let length: CGFloat

        func path(in rect: CGRect) -> Path {
            Path {
                $0.move(to: CGPoint(x: rect.midX, y: rect.midY - length / 2))
                $0.addLine(to: CGPoint(x: rect.midX, y: rect.midY + length / 2))
            }
        }
    }
}

// MARK: - OWSign

/// The symbol of a card's header, or of a row that names a part of the app.
struct OWSign: View {
    let symbol: String
    /// On the flat page a row's symbol is as grey as the row's text, so that it weighs less than a title's.
    var inRow = false

    var body: some View {
        let lines = ThemeManager.drawsLines
        OWSymbol(name: symbol, size: lines ? 13 : 10, weight: lines ? .regular : .semibold)
            // accentDeep at full opacity: bright accent at 0.75 on white is ~1.9:1. In a theme of lines
            // it stands alone in the margin: the size of the text beside it, and the ink of a title.
            .foregroundColor(!lines ? OWColor.accentDeep : (inRow ? OWColor.inkSoft : OWColor.ink))
            // Its row is aligned by the top, and symbols differ in height: a place as high as the line of
            // text beside it (17 pt) puts each in the middle of that line.
            .frame(height: lines && inRow ? 17 : nil)
    }
}

// MARK: - OWCardHeader

struct OWCardHeader: View {
    let title: String
    let icon: String
    var help: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if !ThemeManager.drawsLines {
                RoundedRectangle(cornerRadius: 1)
                    .fill(OWColor.accent)
                    .frame(width: 2, height: 13)
            }
            OWSign(symbol: icon).owMark(spacing: 6)
            // The brand serif, at the top of the type scale, in full ink — headers were
            // 11pt inkSoft, i.e. lighter than the content beneath them.
            Text(title)
                .font(OWFont.serif(13))
                .foregroundColor(OWColor.ink)
            if let help {
                OWInfoTip(text: help, subject: title)
            }
        }
        .owMarkedRow(spacing: 6)
    }
}

// MARK: - OWInfoTip (visible ⓘ that reveals a help bubble)

/// A small info icon next to a label. Hovering it, clicking it or pressing Space on it shows a
/// styled help bubble; VoiceOver reads the text without opening it.
/// Uses a popover (not `.help()`, which is unreliable inside a MenuBarExtra popover)
/// so the bubble is always visible and never clipped by the card bounds.
struct OWInfoTip: View {
    let text: String
    /// What the text is about, for VoiceOver ("Help: Overlay face"): several icons that are all
    /// called "Help" cannot be told apart.
    var subject: String? = nil
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundColor(ThemeManager.drawsLines ? OWColor.inkFaint : OWColor.accentDeep)
                .contentShape(Rectangle())
        }
            .buttonStyle(.plain)
            .accessibilityLabel(subject.map { "Help: \($0)" } ?? "Help")
            .accessibilityValue(text)
            .onHover { show = $0 }
            .popover(isPresented: $show, arrowEdge: .bottom) {
                Text(text)
                    .font(OWFont.body(11))
                    .foregroundColor(OWColor.ink)
                    .frame(width: 232, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .background(OWColor.page)
            }
    }
}

// MARK: - OWPickerRow

struct OWPickerRow<Content: View>: View {
    let label: String
    let labelWidth: CGFloat
    let content: Content

    init(label: String, labelWidth: CGFloat = 60, @ViewBuilder content: () -> Content) {
        self.label = label
        self.labelWidth = labelWidth
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(OWFont.body(11))
                .foregroundColor(OWColor.inkSoft)
                .frame(width: labelWidth, alignment: .leading)
            content
        }
    }
}

// MARK: - OWInternalDivider

struct OWInternalDivider: View {
    var body: some View {
        Rectangle()
            .fill(OWColor.line)
            .frame(height: ThemeManager.drawsLines ? 1 : 0.5)
    }
}

// MARK: - OWListFace

/// A closed list: what is chosen, and the arrows that say it opens. The three pickers share it.
struct OWListFace: View {
    /// A list whose place is not the rest of its row. One width for all of them, so that their edges
    /// stand under each other: the longest value, "Right Option", takes 119.
    static let width: CGFloat = 128

    let value: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        HStack(spacing: 4) {
            Text(value)
                .font(OWFont.value())
                .foregroundColor(OWColor.ink)
                .lineLimit(1)
                .frame(minHeight: 16)   // 26 pt with the padding, whatever the font
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(OWColor.listArrows)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(shape.fill(OWColor.pickerBg)
            .overlay(shape.strokeBorder(OWColor.listBorder, lineWidth: 1)))
    }
}

// MARK: - OWMenuPicker (custom SwiftUI dropdown — avoids dark AppKit NSPopUpButton)

struct OWMenuPicker<T: Hashable>: View {
    @Binding var selection: T
    let options: [(id: T, label: String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.id) { option in
                Button {
                    selection = option.id
                } label: {
                    if option.id == selection {
                        Label(option.label, systemImage: "checkmark")
                    } else {
                        Text(option.label)
                    }
                }
            }
        } label: {
            OWListFace(value: currentLabel)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
    }

    private var currentLabel: String {
        options.first(where: { $0.id == selection })?.label ?? ""
    }
}

// MARK: - OWSearchablePicker (sectioned, searchable, captioned popover picker)

/// One row in an `OWSearchablePicker`.
struct OWPickerOption: Identifiable, Equatable {
    let id: String
    /// Shown when the list is browsed by section.
    let label: String
    /// Shown instead of `label` while a search is active, when the section header is no
    /// longer next to the row to give it context (`Greek · F1 · Female`). Defaults to `label`.
    var searchLabel: String?
    /// Small trailing annotation (`~40% errors`). Nil for most rows — a badge every row
    /// carries is noise that belongs in the section caption instead.
    var badge: String?
    /// Extra terms the search should match beyond the labels — ISO codes, mainly.
    var keywords: [String] = []

    var resolvedSearchLabel: String { searchLabel ?? label }
}

/// A group of options with an optional explanatory caption.
struct OWPickerSection: Identifiable {
    let id: String
    /// Uppercased header. Empty for a leading section that needs no title (a pinned row).
    let title: String
    /// One line explaining what the section means. This is the point of the control:
    /// a category should never have to be inferred from its name.
    var caption: String?
    /// A convenience shortcut whose rows also appear in a full section below. Hidden while
    /// searching so a match isn't listed twice.
    var isShortcut: Bool = false
    let options: [OWPickerOption]
}

/// `OWMenuPicker`'s collapsed control over a searchable popover list.
///
/// Replaces `OWGroupedMenuPicker` (nested submenus), which stopped scaling once Dictate
/// grew to 100 languages and Voice to 33 language groups: submenus have no search, and
/// finding "Malayalam" meant knowing which submenu it lived in.
///
/// Sections carry captions and rows carry badges so both pickers can explain themselves
/// inline rather than in a help tooltip nobody opens.
struct OWSearchablePicker: View {
    @Binding var selection: String
    let sections: [OWPickerSection]
    var placeholder: String = "Search…"
    /// Shown collapsed when `selection` matches nothing — a stale pref, mainly.
    var emptyLabel: String = "Select…"
    /// Fully-qualified text for the collapsed control (`Greek · F1 (Female)`). The row
    /// label alone is often ambiguous once section headers are out of view.
    var currentLabelOverride: String?

    @State private var showPopover = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            OWListFace(value: currentLabel).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                TextField(placeholder, text: $query)
                    .textFieldStyle(.roundedBorder)
                    .font(OWFont.body(11))
                    .focused($searchFocused)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(filteredSections) { section in
                            if !section.title.isEmpty {
                                header(section.title)
                            }
                            // Captions are hidden while searching: the result list is a
                            // flat set of matches, so a section's explanation no longer
                            // describes what sits under it.
                            if let caption = section.caption, isSearching == false {
                                Text(caption)
                                    .font(OWFont.body(9))
                                    .foregroundColor(OWColor.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 18)
                                    .padding(.bottom, 2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            ForEach(section.options) { option in
                                row(option)
                            }
                        }
                        if filteredSections.isEmpty {
                            Text("No matches")
                                .font(OWFont.body(11))
                                .foregroundColor(OWColor.inkSoft)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 8)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(width: 268, height: 280)
            }
            .padding(8)
            .background(OWColor.page)
            // A 100-row list is unusable without typing, so land the caret in the field.
            .onAppear { searchFocused = true }
        }
        // Selecting a row clears `query`, but dismissing by click-outside or Escape does
        // not — without this, reopening shows a stale filtered list with its captions
        // suppressed and no hint why.
        .onChange(of: showPopover) { _, shown in
            if !shown { query = "" }
        }
    }

    private var isSearching: Bool { PickerSearch.isActive(query) }

    private var filteredSections: [OWPickerSection] {
        guard isSearching else { return sections }
        // Shortcut sections repeat rows that also live in a full section below (Dictate's
        // "Common" duplicates 17 languages). Browsing wants both — the caption says so —
        // but under a query the captions are hidden and the repeat just looks like the
        // same language listed twice, so shortcuts drop out of results.
        var seen = Set<String>()
        return sections.filter { !$0.isShortcut }.compactMap { section in
            let hits = section.options.filter { option in
                guard !seen.contains(option.id) else { return false }
                let hit = PickerSearch.matches(
                    query: query, label: option.label,
                    searchLabel: option.resolvedSearchLabel, keywords: option.keywords)
                if hit { seen.insert(option.id) }
                return hit
            }
            guard !hits.isEmpty else { return nil }
            return OWPickerSection(id: section.id, title: section.title,
                                   caption: section.caption, isShortcut: section.isShortcut,
                                   options: hits)
        }
    }

    private var currentLabel: String {
        if let override = currentLabelOverride, !override.isEmpty { return override }
        for section in sections {
            if let hit = section.options.first(where: { $0.id == selection }) { return hit.label }
        }
        return emptyLabel
    }

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(OWFont.body(9))
            .foregroundColor(OWColor.inkFaint)
            .padding(.top, 6)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ option: OWPickerOption) -> some View {
        Button {
            selection = option.id
            query = ""
            showPopover = false
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 12)
                    .foregroundColor(OWColor.listTick)
                    .opacity(option.id == selection ? 1 : 0)
                Text(isSearching ? option.resolvedSearchLabel : option.label)
                    .font(OWFont.body(11))
                    .foregroundColor(OWColor.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let badge = option.badge {
                    Text(badge)
                        .font(OWFont.body(9))
                        .foregroundColor(OWColor.inkSoft)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - OWAppPicker (searchable picker: favorites + every installed app)

/// Like `OWMenuPicker`, but backs a long, searchable list. The collapsed control
/// shows the current selection; tapping it opens a popover with a search field,
/// a "Favorites" section (the curated dev/terminal apps), an "Installed apps"
/// section (everything found on disk, type-to-filter), and a "Custom…" escape.
///
/// `selection` carries: a favorite id (its name), an installed app's bundle id,
/// or `"CUSTOM"`. `onSelect` fires with that id after a pick.
struct OWAppPicker: View {
    @Binding var selection: String
    let favorites: [AppEntry]   // bundleID holds the favorite's id (a display name)
    let installed: [AppEntry]
    let onSelect: (String) -> Void

    @State private var showPopover = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            OWListFace(value: currentLabel).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Search apps…", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .font(OWFont.body(11))
                    .focused($searchFocused)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        if !filteredFavorites.isEmpty {
                            header("Favorites")
                            ForEach(filteredFavorites, id: \.bundleID) { fav in
                                row(id: fav.bundleID, label: fav.name)
                            }
                        }
                        if !filteredApps.isEmpty {
                            header("Installed apps")
                            ForEach(filteredApps, id: \.bundleID) { app in
                                row(id: app.bundleID, label: app.name)
                            }
                        }
                        Divider().padding(.vertical, 3)
                        row(id: "CUSTOM", label: "Custom…")
                    }
                    .padding(.vertical, 2)
                }
                .frame(width: 240, height: 250)
            }
            .padding(8)
            .background(OWColor.page)
            // Every installed app is in this list, so it is unusable without typing.
            .onAppear { searchFocused = true }
        }
        // Picking a row clears `query`, but dismissing by click-outside or Escape does not,
        // so reopening would show a stale filtered list with no hint why. Same fix as
        // `OWSearchablePicker`; this control predates it and had the bug independently.
        .onChange(of: showPopover) { _, shown in
            if !shown { query = "" }
        }
    }

    private var filteredApps: [AppEntry] {
        AppFilter.match(installed, query: query)
    }

    private var filteredFavorites: [AppEntry] {
        AppFilter.match(favorites, query: query)
    }

    private var currentLabel: String {
        if selection == "CUSTOM" { return "Custom…" }
        if let fav = favorites.first(where: { $0.bundleID == selection }) { return fav.name }
        if let app = installed.first(where: { $0.bundleID == selection }) { return app.name }
        return selection.isEmpty ? "Select app…" : selection
    }

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(OWFont.body(9))
            .foregroundColor(OWColor.inkFaint)
            .padding(.top, 4)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(id: String, label: String) -> some View {
        Button {
            selection = id
            onSelect(id)
            query = ""
            showPopover = false
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 12)
                    .foregroundColor(OWColor.listTick)
                    .opacity(id == selection ? 1 : 0)
                Text(label)
                    .font(OWFont.body(11))
                    .foregroundColor(OWColor.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - OWCheckbox (custom SwiftUI checkbox — avoids dark AppKit NSButton)

struct OWCheckbox: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            let lines = ThemeManager.drawsLines
            let shape = RoundedRectangle(cornerRadius: lines ? 3 : 4, style: .continuous)
            HStack(spacing: lines ? 8 : 5) {
                ZStack {
                    shape
                        .fill(isOn ? OWColor.accent : Color.clear)
                        .overlay(shape.strokeBorder(
                            isOn ? (lines ? OWColor.accentDeep : OWColor.accent) : OWColor.checkboxBorder,
                            lineWidth: 1))
                        .frame(width: lines ? 14 : 13, height: lines ? 14 : 13)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(OWColor.onAccent)
                    }
                }
                .animation(.easeInOut(duration: 0.12), value: isOn)
                Text(label)
                    .font(OWFont.body(11))
                    .foregroundColor(OWColor.ink)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The box is drawn, so VoiceOver is given the system's own checkbox: label, on or off, press.
        .accessibilityRepresentation { Toggle(label, isOn: $isOn) }
    }
}

// MARK: - InlineBadge

struct InlineBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(OWFont.caption())
            .foregroundColor(OWColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(color.opacity(0.14))
            )
    }
}

// MARK: - ModernStatusRow

struct ModernStatusRow: View {
    let label: String
    let subtitle: String
    let port: String
    let status: VoiceServerStatus

    var body: some View {
        let lines = ThemeManager.drawsLines
        HStack(alignment: lines ? .top : .center, spacing: 8) {
            ZStack {
                Circle()
                    .fill(dotColor.opacity(lines ? 0 : 0.18))
                    .frame(width: 18, height: 18)
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
            }
            .frame(height: lines ? 17 : nil)   // the label's line, as OWSign
            .owMark(spacing: 8)

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(OWFont.body(11))
                    .foregroundColor(OWColor.ink)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(OWFont.caption(10))
                        .foregroundColor(OWColor.inkSoft)
                }
            }

            Spacer()

            Text(":\(port)")
                .font(OWFont.value())
                .foregroundColor(OWColor.value)
                .padding(.horizontal, lines ? 0 : 5)
                .padding(.vertical, lines ? 0 : 2)
                .frame(height: lines ? 17 : nil)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(lines ? Color.clear : OWColor.pillFill)
                )
        }
        .owMarkedRow(spacing: 8)
        .padding(.vertical, lines ? 0 : 4)
        // On screen only the dot's colour says it.
        .accessibilityElement(children: .combine)
        .accessibilityValue(status.rawValue)
    }

    private var dotColor: Color {
        switch status {
        case .running: return OWColor.live
        case .starting: return OWColor.warn
        case .error: return OWColor.recording
        case .stopped: return OWColor.inkFaint
        }
    }
}

// MARK: - OWSlider (branded slider — the system knob is drawn by AppKit and can't be tinted)

struct OWSlider: View {
    /// What it sets, and its value in words: VoiceOver reads both.
    let label: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.05
    /// Called when a drag finishes, so callers can persist once instead of on every step.
    var onCommit: (() -> Void)? = nil

    private static let knob: CGFloat = 13
    private var track: CGFloat { ThemeManager.drawsLines ? 2 : 4 }

    var body: some View {
        GeometryReader { geo in
            let usable = max(geo.size.width - Self.knob, 1)
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let x = usable * CGFloat(min(max(fraction, 0), 1))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(OWColor.track)
                    .frame(height: track)
                Capsule()
                    .fill(ThemeManager.drawsLines ? OWColor.accentDeep : OWColor.accent)
                    .frame(width: x + Self.knob / 2, height: track)
                Circle()
                    .fill(OWColor.surface)
                    .overlay(Circle().stroke(OWColor.accentDeep, lineWidth: 1.5))
                    .frame(width: Self.knob, height: Self.knob)
                    .offset(x: x)
            }
            .frame(height: Self.knob)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let raw = Double((g.location.x - Self.knob / 2) / usable)
                        let span = range.upperBound - range.lowerBound
                        let stepped = (raw * span / step).rounded() * step + range.lowerBound
                        value = min(max(stepped, range.lowerBound), range.upperBound)
                    }
                    .onEnded { _ in onCommit?() }
            )
            // As the system's own controls: Tab reaches it when keyboard navigation is on.
            .focusable(interactions: .activate)
            .onMoveCommand { direction in
                switch direction {
                case .right, .up: nudge(step)
                case .left, .down: nudge(-step)
                default: break
                }
            }
            // The track is drawn, so VoiceOver is given the system's own slider.
            .accessibilityRepresentation {
                Slider(value: Binding(get: { value }, set: { value = $0; onCommit?() }), in: range, step: step) {
                    Text(label)
                }
                .accessibilityValue(valueText)
            }
        }
        .frame(height: Self.knob)
    }

    private func nudge(_ delta: Double) {
        value = min(max(value + delta, range.lowerBound), range.upperBound)
        onCommit?()
    }
}

// MARK: - OWTextField (the app's own field: .roundedBorder draws the system's bezel)

struct OWTextField: View {
    let placeholder: String
    @Binding var text: String
    var isError: Bool = false

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(OWFont.value())
            .foregroundColor(OWColor.ink)
            .frame(minHeight: 16)
            .owFieldFace(isError: isError)
    }
}

/// A permission row that *looks* clickable — the plain status row gave no hint that
/// tapping opens System Settings, so nobody discovered it.
struct OWPermissionRow: View {
    let label: String
    let granted: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let lines = ThemeManager.drawsLines
        // On a card a missing grant fills its row. On the flat page the triangle in the margin and
        // "Grant" say it, and the row under the pointer is filled a little past its text.
        let fill: Color = !granted && !lines ? OWColor.warn.opacity(0.10)
            : (isHovered ? OWColor.pillFill.opacity(lines ? 1 : 0.6) : .clear)
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundColor(granted ? OWColor.live : OWColor.warn)
                    .owMark(spacing: 6)
                Text(label)
                    .font(OWFont.body(11))
                    .foregroundColor(granted ? OWColor.inkSoft : OWColor.ink)
                Spacer(minLength: 6)
                if !granted {
                    Text("Grant")
                        .font(OWFont.body(11))
                        .foregroundColor(OWColor.accentDeep)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(OWColor.inkFaint)
            }
            .owMarkedRow(spacing: 6)
            .padding(.horizontal, lines ? 0 : 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6)
                    .fill(fill)
                    .padding(.horizontal, lines ? -6 : 0)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) { isHovered = hovering }
            if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .accessibilityLabel("\(label): \(granted ? "granted" : "not granted"). Opens System Settings.")
        // The rows stand closer on the flat page, and the button keeps its height: it takes no click outside of its frame.
        .padding(.vertical, lines ? -2.5 : 0)
    }
}

// MARK: - OWStatusLine

/// One line with an icon: good news, a problem, or neither. A problem is the loud one.
struct OWStatusLine: View {
    let line: VoiceServerStatus.Line

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundColor(iconColor)
                .accessibilityHidden(true)
                .owMark(spacing: 6)
            Text(line.text)
                .font(OWFont.body(11))
                .foregroundColor(line.kind == .problem ? OWColor.ink : OWColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .owMarkedRow(spacing: 6)
    }

    private var icon: String {
        switch line.kind {
        case .good: return "checkmark.circle.fill"
        case .problem: return "exclamationmark.triangle.fill"
        case .neutral: return "minus.circle"
        }
    }

    private var iconColor: Color {
        switch line.kind {
        case .good: return OWColor.live
        case .problem: return OWColor.warn
        case .neutral: return OWColor.inkFaint
        }
    }
}

// MARK: - OWClick

/// For a button whose press puts another button in its place: the second click of a double click lands on
/// what is there now, which nobody meant to press.
enum OWClick {
    /// The last press that counted, and the last event that was looked at.
    private static var taken: (time: TimeInterval, place: NSPoint)?
    private static var seen: TimeInterval?

    /// Whether this press comes too soon after the last one that counted: within a double click, and at its place.
    ///
    /// Not by `clickCount`: macOS counts from 1 again when the pointer moved 2 pt meanwhile, and counts a click
    /// that only closed a list. The keyboard is another event. A press from VoiceOver or Voice Control is none:
    /// `currentEvent` is then still the last one, so an event that was looked at once is not looked at again.
    static func isRepeated() -> Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseUp, event.timestamp != seen else { return false }
        let time = event.timestamp, place = event.locationInWindow
        seen = time
        if let taken, time - taken.time < NSEvent.doubleClickInterval + 0.2,   // that is from press to press
           hypot(place.x - taken.place.x, place.y - taken.place.y) < 10 { return true }
        taken = (time, place)
        return false
    }
}

// MARK: - Button Styles

struct OWPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(OWFont.body(11).weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, ThemeManager.drawsLines ? 4.5 : 6)
            .background(
                RoundedRectangle(cornerRadius: ThemeManager.drawsLines ? OWLines.corner : 7, style: .continuous)
                    .fill(OWColor.accent.opacity(configuration.isPressed ? 0.85 : 1.0))
            )
            .foregroundColor(OWColor.onAccent)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct OWRowButtonStyle: ButtonStyle {
    var tinted: Bool = false
    var urgent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let color: Color = tinted ? OWColor.success : (urgent ? OWColor.warn : OWColor.inkSoft)
        let lines = ThemeManager.drawsLines
        let pressed = configuration.isPressed
        // On the flat page every button is the same grey, and what it is for is said by the colour of its words.
        let fill = lines ? (pressed ? OWColor.line : OWColor.pillFill)
            : (tinted || urgent ? color.opacity(pressed ? 0.22 : OWTheme.tintOpacity)
                                : OWColor.pillFill.opacity(pressed ? 1.0 : 0.7))
        configuration.label
            .font(OWFont.body(11))
            .padding(.horizontal, lines ? 9 : 8)
            .padding(.vertical, lines ? 2 : 5)
            .frame(minHeight: lines ? 26 : nil)   // as the lists, also with a symbol that is taller than the words
            .background(
                RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6, style: .continuous).fill(fill)
            )
            .foregroundColor(color)
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - PortField

struct PortField: View {
    let label: String
    @Binding var port: Int
    var disabled: Bool = false
    @State private var text: String = ""

    private var isValid: Bool {
        guard let p = Int(text) else { return false }
        return TTSPort.validRange.contains(p)
    }

    var body: some View {
        HStack {
            if !label.isEmpty {
                Text(label)
                    .font(OWFont.body(11))
                    .frame(minWidth: 60, alignment: .leading)
            }
            field
                .font(OWFont.value())
                .frame(width: 70)
                .accessibilityLabel("Port")
                .disabled(disabled)
                .opacity(disabled ? 0.45 : 1.0)
                .foregroundColor(isValid || text.isEmpty ? OWColor.ink : OWColor.danger)
                .onAppear { text = "\(port)" }
                .onChange(of: text) { _, newValue in
                    if let p = Int(newValue), TTSPort.validRange.contains(p) {
                        port = p
                    }
                }
                .onChange(of: port) { _, newPort in
                    let portStr = "\(newPort)"
                    if text != portStr { text = portStr }
                }
        }
    }

    /// The system's bezel on a card, the app's own field on the flat page. A text field's style can't be
    /// chosen by a value, so this is a branch: the text is kept above it.
    @ViewBuilder
    private var field: some View {
        if ThemeManager.drawsLines {
            TextField("", text: $text).textFieldStyle(.plain).frame(minHeight: 16)
                .owFieldFace(isError: !isValid && !text.isEmpty)
        } else {
            TextField("", text: $text).textFieldStyle(.roundedBorder)
        }
    }
}
