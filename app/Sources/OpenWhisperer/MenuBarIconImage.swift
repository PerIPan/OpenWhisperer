import AppKit
import OpenWhispererKit
import SwiftUI

extension MenuBarIcon {
    /// The symbol with `words` as its description, which is what the menubar item is called for
    /// VoiceOver: it does not take a label set in SwiftUI, only the image's own. The same size and a
    /// template image like `Image(systemName:)`, so it looks the same and follows a dark menu bar.
    var image: Image {
        Self.images[self].map { Image(nsImage: $0) } ?? Image(systemName: symbol)
    }

    /// Made once: a new image at every change of the app's state would be a new icon each time.
    private static let images: [MenuBarIcon: NSImage] = Dictionary(uniqueKeysWithValues: allCases.compactMap { icon in
        NSImage(systemSymbolName: icon.symbol, accessibilityDescription: icon.words).map { (icon, $0) }
    })
}
