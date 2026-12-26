import AppKit
import OpenWhispererKit
import SwiftUI

/// Programs on this Mac that use the app's local server, each with a light: green when it called
/// just before the look (`Integration.isConnected`).
///
/// The light is read, never watched (owner, 26 Dec 2026: "keep the process light"): once when the
/// tab opens and once per press of Check again. Nothing that runs by itself belongs in this file.
struct IntegrationsCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var connected: Set<Integration>
    @State private var isOpen: Bool
    /// Turns the arrow once per press, so that a look with the same answer is seen too.
    @State private var turns = 0

    /// Set only to draw a picture of the section; the app reads both as the tab opens.
    private let givenConnected: Set<Integration>?
    private let givenIsOpen: Bool?

    init(connected: Set<Integration>? = nil, isOpen: Bool? = nil) {
        givenConnected = connected
        givenIsOpen = isOpen
        _connected = State(initialValue: connected ?? [])
        _isOpen = State(initialValue: isOpen ?? (connected?.isEmpty == false))
    }

    var body: some View {
        OWCard {
            VStack(alignment: .leading, spacing: 10) {
                header
                if isOpen {
                    ForEach(Array(Integration.allCases.enumerated()), id: \.element) { index, integration in
                        if index > 0 { OWInternalDivider() }
                        row(integration)
                    }
                    checkAgain
                }
            }
        }
        .onAppear {
            let found = givenConnected ?? look()
            connected = found
            isOpen = givenIsOpen ?? !found.isEmpty
        }
    }

    private func look() -> Set<Integration> { TTSHTTPServer.integrationCalls.connected() }

    /// One button over the whole row. The info icon is a button too, so it lies on top, in a place
    /// the row keeps free for it.
    private var header: some View {
        let title = OWCardHeader(title: Integration.title, icon: "puzzlepiece.extension")
        let infoTip = OWInfoTip(text: Integration.help, subject: Integration.title)
        let summary = isOpen ? nil : Integration.summary(of: connected)
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { isOpen.toggle() }
        } label: {
            HStack(spacing: 6) {
                title
                infoTip.hidden()
                Spacer(minLength: 6)
                if let summary {
                    Circle()
                        .fill(OWColor.live)
                        .frame(width: 7, height: 7)
                    Text(summary)
                        .font(OWFont.caption())
                        .foregroundColor(OWColor.inkSoft)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(OWColor.inkFaint)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Integration.title)
        .accessibilityValue([isOpen ? "expanded" : "collapsed", summary].compactMap { $0 }.joined(separator: ", "))
        .overlay(alignment: .leading) {
            HStack(spacing: 6) {
                title.hidden()
                infoTip
            }
        }
    }

    private func row(_ integration: Integration) -> some View {
        let isConnected = connected.contains(integration)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: isConnected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 10))
                .foregroundColor(isConnected ? OWColor.live : OWColor.inkFaint)
                .frame(width: 14)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(integration.name)
                        .font(OWFont.body(12))
                        .foregroundColor(OWColor.ink)
                    Text(Integration.statusText(isConnected: isConnected))
                        .font(OWFont.caption())
                        .foregroundColor(isConnected ? OWColor.inkSoft : OWColor.inkFaint)
                    Spacer(minLength: 6)
                    Button("GitHub") { NSWorkspace.shared.open(integration.page) }
                        .buttonStyle(OWRowButtonStyle())
                        .accessibilityLabel("\(integration.name) on GitHub")
                }
                ForEach([integration.whatItIs, integration.withOpenWhisperer, integration.limit], id: \.self) { line in
                    Text(line)
                        .font(OWFont.caption())
                        .foregroundColor(OWColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var checkAgain: some View {
        HStack {
            Spacer()
            Button {
                connected = look()
                if !reduceMotion { withAnimation(.easeInOut(duration: 0.5)) { turns += 1 } }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(Double(turns) * 360))
                    Text(Integration.checkAgain)
                }
            }
            .buttonStyle(OWRowButtonStyle())
            .accessibilityLabel("Check again for integrations")
        }
    }
}
