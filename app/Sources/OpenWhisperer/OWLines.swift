import OpenWhispererKit
import SwiftUI

// The measures of a theme of lines (`OWTheme.structure`), and the modifiers that put a thing in its
// place there and leave it alone in every other theme.
//
// Each hands SwiftUI another number, never another view. So what stands inside keeps its state when the
// theme is changed, and a theme of cards is drawn by the same code as before.

enum OWLines {
    /// From the window's edge to where every text begins, and from its end to the other edge.
    static let textEdge: CGFloat = 52
    static let trailing: CGFloat = 24
    /// Around a section: from the line above it to its first row, and from its last to the next line.
    static let section = EdgeInsets(top: 20, leading: textEdge, bottom: 23, trailing: trailing)
    /// From the middle of a mark to the text it belongs to.
    static let markToText: CGFloat = 21
    /// A list, a field, a button.
    static let corner: CGFloat = 5
}

/// The groups of a window, one under the other: cards with a gap between them, or sections that touch,
/// each with its line.
struct OWSections<Content: View>: View {
    var gap: CGFloat = 12
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: ThemeManager.drawsLines ? 0 : gap) { content }
    }
}

extension View {
    /// A mark beside a text: a tick, a state's dot, a symbol, a spinner. In a theme of lines it hangs in
    /// the margin and takes no room, so that its text begins where every other does. `width` is the place
    /// it takes in a theme of cards. `spacing` is that of its row, which takes `owMarkedRow` with the
    /// same number: without it the text stands that far to the right.
    func owMark(width: CGFloat? = nil, spacing: CGFloat) -> some View {
        let lines = ThemeManager.drawsLines
        return fixedSize()
            .frame(width: lines ? 0 : width)
            .offset(x: lines ? spacing - OWLines.markToText : 0)
    }

    /// The row of such a mark, put on the stack itself.
    func owMarkedRow(spacing: CGFloat) -> some View {
        padding(.leading, ThemeManager.drawsLines ? -spacing : 0)
    }

    /// Rows that stand under another one: moved in on a card, on the one edge in a theme of lines.
    func owIndent(_ width: CGFloat) -> some View {
        padding(.leading, ThemeManager.drawsLines ? 0 : width)
    }

    /// The strips above and below first-run setup's panes.
    func owChrome(vertical: CGFloat) -> some View {
        let lines = ThemeManager.drawsLines
        return padding(.leading, lines ? OWLines.textEdge : 16)
            .padding(.trailing, lines ? OWLines.trailing : 16)
            .padding(.vertical, vertical)
    }

    /// The box of a text field. On the flat page its edge is as dark as an empty checkbox's: an empty field has
    /// nothing else that says what it is, where a list has its words and arrows.
    func owFieldFace(isError: Bool = false) -> some View {
        let lines = ThemeManager.drawsLines
        let shape = RoundedRectangle(cornerRadius: lines ? OWLines.corner : 6)
        let edge = lines ? OWColor.checkboxBorder : OWColor.pickerBorder
        return padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(shape.fill(OWColor.pickerBg))
            .overlay(shape.inset(by: lines ? 0.5 : 0)
                .stroke(isError ? OWColor.danger : edge, lineWidth: 1))
    }
}
