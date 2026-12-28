import Foundation
import OpenWhispererKit

/// Checks for `OverlaySize` — parse/clamp/format of the overlay's persisted
/// window size pref ("180x64").
func overlaySizeFailures() -> [String] {
    var failures: [String] = []
    func expect(_ condition: Bool, _ name: String, _ detail: String) {
        if !condition { failures.append("OverlaySize.\(name): \(detail)") }
    }

    let parsed = OverlaySize.parse("300x120")
    expect(parsed.width == 300 && parsed.height == 120, "parse", "got \(parsed.fileValue)")

    let trimmed = OverlaySize.parse(" 300x120\n")
    expect(trimmed.width == 300 && trimmed.height == 120, "trims", "got \(trimmed.fileValue)")

    let def = OverlaySize.parse(nil)
    expect(def.width == 180 && def.height == 64, "nilDefault", "got \(def.fileValue)")
    expect(OverlaySize.parse("garbage") == OverlaySize.defaultSize, "garbageDefault",
           "got \(OverlaySize.parse("garbage").fileValue)")
    expect(OverlaySize.parse("300x") == OverlaySize.defaultSize, "partialDefault",
           "got \(OverlaySize.parse("300x").fileValue)")

    let low = OverlaySize.parse("100x40")
    expect(low.width == 180 && low.height == 64, "clampLow", "got \(low.fileValue)")
    let high = OverlaySize.parse("2400x1200")
    expect(high.width == 1_600 && high.height == 1_000, "clampHigh", "got \(high.fileValue)")
    let mixed = OverlaySize.parse("100x120")
    expect(mixed.width == 180 && mixed.height == 120, "clampIndependent", "got \(mixed.fileValue)")

    expect(def.fileValue == "180x64", "fileValue", "got \(def.fileValue)")
    let roundTrip = OverlaySize.parse(OverlaySize.parse("300x120").fileValue)
    expect(roundTrip.width == 300 && roundTrip.height == 120, "roundTrip", "got \(roundTrip.fileValue)")

    // A drag of an edge. The window of LED Bars is a line higher while it says who speaks, and that line
    // is never stored: only what the drag changed is. A window that goes from `from` to `to` points:
    let given = OverlaySize(width: 220, height: 84)
    let line = 15.0
    let drags: [(what: String, from: Double, to: Double, height: Double)] = [
        ("higher, without a name", 84, 104, 104),
        ("higher, with a name", 84 + line, 104 + line, 104),
        ("a side edge, with a name", 84 + line, 84 + line, 84),
        ("to the least height, with a name", 84 + line, OverlaySize.minHeight + line, OverlaySize.minHeight),
        // The window is not fitted during a drag, so it stays as high as the user has it.
        ("a side edge, and the name went meanwhile", 84 + line, 84 + line, 84),
        ("a side edge, and a name came meanwhile", 84, 84, 84),
        ("begun while the window still grew for a name", 90, 90, 84),
    ]
    for drag in drags {
        let got = given.dragged(toWidth: 300, heightBy: drag.to - drag.from)
        expect(got == OverlaySize(width: 300, height: drag.height), "dragged", "\(drag.what): got \(got.fileValue), expected 300x\(Int(drag.height))")
    }
    var dragged = given
    for _ in 0..<20 { dragged = dragged.dragged(toWidth: 220, heightBy: 0) }
    expect(dragged == given, "dragged", "20 drags of a side edge made \(dragged.fileValue) of \(given.fileValue)")
    expect(given.dragged(toWidth: 100, heightBy: -60) == OverlaySize(width: OverlaySize.minWidth, height: OverlaySize.minHeight), "dragged", "below the least size")

    return failures
}
