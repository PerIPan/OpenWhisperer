import SwiftUI
import OpenWhispererKit

/// Which pane is showing. Outside the view so the window can be re-fronted onto a
/// specific pane, the same reason `SettingsSelection` exists.
final class FirstRunSelection: ObservableObject {
    @Published var pane: FirstRunPane = .permissions { didSet { answer = nil } }
    /// What Connect said, on the last pane.
    @Published var answer: FirstRunAnswer?
}

struct FirstRunAnswer: Equatable {
    /// Every press gives a new one, though Reconnect pressed twice says the same twice.
    let id = UUID()
    let platform: Platform
    let ok: Bool
    let message: String
}

/// First-run setup: four panes, skippable throughout, with download status in the chrome.
///
/// Replaces what first launch used to do — open Settings on General after 0.5 s, then drop
/// an `InstructionWindow` full of JSON over it a second later, while 1.5 GB downloaded
/// behind. Settings is where you return to change one thing; it was standing in for a
/// screen that did not exist.
///
/// Three rules this view exists to keep:
///
/// - **Nothing blocks.** Every pane advances (`FirstRunPane.blocksAdvance` is the named
///   rule), and "Skip setup" is always present. A user who skips lands exactly where they
///   landed before this sheet existed, so the worst case is the old behaviour.
/// - **No second source of truth.** Every control writes the same file under
///   `Paths` that Settings writes. There is no first-run copy of a preference to drift.
/// - **Download status is chrome, not a pane.** The model fetch starts at launch and
///   outlives all four panes, so it lives in a strip that is visible from the first pane
///   to the last.
struct FirstRunView: View {
    @EnvironmentObject var selection: FirstRunSelection
    @EnvironmentObject var serverManager: ServerManager
    @EnvironmentObject var dictationManager: DictationManager
    @EnvironmentObject var accessibilityManager: AccessibilityManager
    /// False only for a picture: the pane at its full height, so that nothing is below the fold.
    var scrolls = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.owTopStrip()
            Divider().overlay(OWColor.line)

            if scrolls {
                ScrollViewReader { scroll in
                    ScrollView { page.id("page") }
                        // What Connect answered comes last on the page, below the fold: it is brought up.
                        .onChange(of: selection.answer) {
                            if selection.answer != nil { scroll.scrollTo("page", anchor: .bottom) }
                        }
                }
                .frame(height: 330)
            } else {
                page.fixedSize(horizontal: false, vertical: true)   // the height it takes in a ScrollView
            }

            Divider().overlay(OWColor.line)
            downloadStrip.owPlate()
            Divider().overlay(OWColor.line)
            footer.owPlate()
        }
        .frame(width: 520)
    }

    /// Around the panes.
    private static let margin: CGFloat = 16

    private var page: some View {
        let lines = ThemeManager.drawsLines
        let past = lines ? 0 : Self.margin
        return VStack(alignment: .leading, spacing: lines ? 0 : 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(selection.pane.title)
                    .font(lines ? OWFont.title(15) : OWFont.body(15).weight(.semibold))
                    .foregroundColor(OWColor.ink)
                Text(selection.pane.subtitle)
                    .font(OWFont.caption(11))
                    .foregroundColor(OWColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // As much as above a section. The first pane, both permissions missing, is then 8 pt less than
            // its place: with more it scrolls.
            .padding(lines ? EdgeInsets(top: 20, leading: OWLines.textEdge, bottom: 20, trailing: OWLines.trailing) : EdgeInsets())
            // Not on a card, so on glass it needs a plate: from the header down to just
            // below it and as wide as the window. It takes no room. Its lower edge gets the line
            // the other plates have. In a theme of lines there is no margin around it to cover.
            .background {
                OWColor.plate
                    .overlay(alignment: .bottom) {
                        if ThemeManager.surfaces.isGlass { OWColor.line.frame(height: 1) }
                    }
                    .padding(.horizontal, -past).padding(.top, -past).padding(.bottom, lines ? 0 : -6)
            }
            pane
        }
        .padding(lines ? 0 : Self.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Chrome

    private var header: some View {
        let lines = ThemeManager.drawsLines
        let step = lines ? OWColor.accentDeep : OWColor.accent
        return HStack(spacing: 8) {
            ForEach(FirstRunPane.allCases, id: \.self) { p in
                Circle()
                    .fill(p == selection.pane ? step
                          : (p.rawValue < selection.pane.rawValue ? step.opacity(lines ? 0.6 : 0.35)
                                                                  : OWColor.inkFaint.opacity(0.3)))
                    .frame(width: 7, height: 7)
            }
            Text("Step \(selection.pane.step) of \(FirstRunPane.count)")
                .font(OWFont.caption(10))
                .foregroundColor(OWColor.inkFaint)
                .padding(.leading, 2)

            Spacer()

            Button("Skip setup") { FirstRunWindow.finish() }
                .buttonStyle(.plain)
                .font(OWFont.caption(11))
                .foregroundColor(OWColor.inkSoft)
                .help("Close setup. Everything here is also in Settings, and you can reopen this from the menu bar.")
        }
        .owChrome(vertical: 10)
    }

    @ViewBuilder
    private var pane: some View {
        switch selection.pane {
        case .permissions:
            FirstRunPermissionsPane()
                .environmentObject(dictationManager)
                .environmentObject(accessibilityManager)
        case .dictate:
            FirstRunDictatePane().environmentObject(dictationManager)
        case .voice:
            FirstRunVoicePane().environmentObject(serverManager)
        case .agent:
            FirstRunAgentPane()
        }
    }

    /// The one piece of state that spans every pane: both models' progress, what went wrong with
    /// a Try Again, and "ready" only once dictation and spoken replies both work (`SetupModels`).
    private var downloadStrip: some View {
        let models = SetupModels.current(dictation: dictationManager, server: serverManager)
        return VStack(alignment: .leading, spacing: 6) {
            // By position, not by text: the text carries a percentage, and a new identity on
            // every step would restart the spinner.
            ForEach(Array(models.problems.enumerated()), id: \.offset) { _, problem in
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10)).foregroundColor(OWColor.danger)
                        .owMark(width: 14, spacing: 8)
                    Text(problem.text).font(OWFont.caption(11)).foregroundColor(OWColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, ThemeManager.drawsLines ? -8 : 0)   // the gap before the empty spacer
                    Spacer(minLength: 0)
                    Button("Try Again") { retry(problem.retry) }
                        .buttonStyle(OWRowButtonStyle())
                }
                .owMarkedRow(spacing: 8)
            }
            ForEach(Array(models.working.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).scaleEffect(0.6).frame(width: 14, height: 14)
                        .owMark(width: 14, spacing: 8)
                    Text(line).font(OWFont.caption(11)).foregroundColor(OWColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .owMarkedRow(spacing: 8)
            }
            if models.isReady {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10)).foregroundColor(OWColor.live)
                        .owMark(width: 14, spacing: 8)
                    Text("Speech and voice models ready.")
                        .font(OWFont.caption(11)).foregroundColor(OWColor.inkSoft)
                }
                .owMarkedRow(spacing: 8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
        // The window grows for more lines. Without this the strip gave way instead: the usual two
        // download lines fitted, several failures at once were drawn over the footer and the pane.
        .fixedSize(horizontal: false, vertical: true)
        .owChrome(vertical: 6)
    }

    private func retry(_ what: SetupModels.Retry) {
        switch what {
        case .speechModel: dictationManager.retrySTT()
        case .voiceServer: serverManager.startAll()
        case .voiceModel: serverManager.retryVoice()
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if !selection.pane.isFirst {
                Button("Back") {
                    if let p = selection.pane.previous { selection.pane = p }
                }
                .buttonStyle(OWRowButtonStyle())
                .frame(width: 90, alignment: ThemeManager.drawsLines ? .leading : .center)
            }
            Spacer()
            Button(selection.pane.isLast ? "Done" : "Next") {
                if let next = selection.pane.next {
                    selection.pane = next
                } else {
                    FirstRunWindow.finish()
                }
            }
            .buttonStyle(OWPrimaryButtonStyle())
            .frame(width: 110, alignment: ThemeManager.drawsLines ? .trailing : .center)
        }
        .owChrome(vertical: 10)
    }
}
