import Foundation

/// Parse/clamp/format for the overlay's persisted window size pref
/// (`overlay_size`, "180x64"). Same parse-with-default shape as `TTSVolume`
/// and `OverlayStyle`: bad/missing input never breaks the overlay.
public struct OverlaySize: Equatable {
    public static let minWidth: Double = 180, minHeight: Double = 64
    public static let maxWidth: Double = 1_600, maxHeight: Double = 1_000
    /// A fresh install starts at the smallest size (owner, 26 Dec 2026).
    public static let defaultSize = OverlaySize(width: minWidth, height: minHeight)
    /// The default through 2.1, kept by copies installed before 2.2.0.
    public static let installedSize = OverlaySize(width: 220, height: 84)

    /// The size stored the first time 2.2.0 or later runs with no `overlay_size` yet.
    public static func first(setupComplete: Bool) -> OverlaySize {
        setupComplete ? installedSize : defaultSize
    }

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

    /// The canonical pref-file representation.
    public var fileValue: String { "\(Int(width))x\(Int(height))" }
}
