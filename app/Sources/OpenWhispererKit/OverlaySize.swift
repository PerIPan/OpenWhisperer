import Foundation

/// Parse/clamp/format for the overlay's persisted window size pref
/// (`overlay_size`, "180x64"). Same parse-with-default shape as `TTSVolume`
/// and `OverlayStyle`: bad/missing input never breaks the overlay.
public struct OverlaySize: Equatable {
    public static let minWidth: Double = 180, minHeight: Double = 64
    public static let maxWidth: Double = 1_600, maxHeight: Double = 1_000
    /// The smallest size is the default (owner, 26 Dec 2026: "by default should be minimal
    /// size"): for a fresh install, and for every copy whose size was never changed by hand.
    /// Through 2.1 it was 220x84.
    public static let defaultSize = OverlaySize(width: minWidth, height: minHeight)

    public let width: Double
    public let height: Double

    /// Dimensions are clamped independently to the min/max bounds.
    public init(width: Double, height: Double) {
        self.width = min(max(width, Self.minWidth), Self.maxWidth)
        self.height = min(max(height, Self.minHeight), Self.maxHeight)
    }

    /// Trims and parses a "WxH" pref-file string; anything unrecognized → default.
    public static func parse(_ raw: String?) -> OverlaySize {
        guard let raw else { return defaultSize }
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "x")
        guard parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]) else {
            return defaultSize
        }
        return OverlaySize(width: w, height: h)
    }

    /// The size after the user has dragged an edge: the width the window now has, and a height that is
    /// changed by as much as the drag changed the window's. Never the window's own height: LED Bars is a
    /// line higher while it says who speaks, a name can come or go during the drag, and stored it would
    /// make the overlay higher for good. With Wave the height is not the user's: `change` is 0 then.
    public func dragged(toWidth width: Double, heightBy change: Double) -> OverlaySize {
        OverlaySize(width: width, height: height + change)
    }

    /// The canonical pref-file representation.
    public var fileValue: String { "\(Int(width))x\(Int(height))" }
}
