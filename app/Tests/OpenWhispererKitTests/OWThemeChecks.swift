import Foundation
import OpenWhispererKit

func owThemeFailures() -> [String] {
    var failures: [String] = []

    // Persisted values round-trip, and anything unrecognised falls back rather than leaving
    // the UI unstyled.
    for theme in OWTheme.allCases {
        if OWTheme.parse(theme.rawValue) != theme {
            failures.append("OWTheme.parse round-trip failed for '\(theme.rawValue)'")
        }
    }
    for raw in ["CREAM", " dark\n", "Sky"] where OWTheme.parse(raw) == .cream && raw != "CREAM" {
        // case/whitespace normalisation should resolve these to a real theme
        failures.append("OWTheme.parse did not normalise '\(raw)'")
    }
    if OWTheme.parse("CREAM") != .cream { failures.append("OWTheme.parse: uppercase cream") }
    if OWTheme.parse(" dark\n") != .dark { failures.append("OWTheme.parse: whitespace dark") }
    for raw in [nil, "", "   ", "nonsense", "solarized"] {
        if OWTheme.parse(raw) != .default {
            failures.append("OWTheme.parse(\(raw ?? "nil")) should fall back to the default")
        }
    }
    if OWTheme.default != .champagne {
        failures.append("OWTheme.default should be .champagne (the brand palette) as of 2.0.1")
    }

    // Cream is the only theme that tracks the system appearance; every other theme must hold
    // its look, so its two palettes are identical.
    if OWTheme.cream.palettes.light == OWTheme.cream.palettes.dark {
        failures.append("OWTheme.cream must differ between light and dark")
    }
    for theme in OWTheme.allCases where theme != .cream {
        if theme.palettes.light != theme.palettes.dark {
            failures.append("OWTheme.\(theme.rawValue) must not vary with system appearance")
        }
    }

    // Every palette must be legible: page and ink can't collide, and no token may be left at
    // an unset-looking default. A theme that shipped with page == ink would be unreadable.
    for theme in OWTheme.allCases {
        for (name, p) in [("light", theme.palettes.light), ("dark", theme.palettes.dark)] {
            if p.page == p.ink {
                failures.append("OWTheme.\(theme.rawValue) [\(name)]: page and ink are identical")
            }
            if p.accent == p.onAccent {
                failures.append("OWTheme.\(theme.rawValue) [\(name)]: accent and onAccent collide")
            }
            // Crude contrast guard: the page and ink must differ substantially in luminance.
            if luminanceGap(p.page, p.ink) < 0.35 {
                failures.append(
                    "OWTheme.\(theme.rawValue) [\(name)]: page/ink contrast too low "
                        + "(\(String(format: "%.2f", luminanceGap(p.page, p.ink))))")
            }
            if luminanceGap(p.accent, p.onAccent) < 0.35 {
                failures.append(
                    "OWTheme.\(theme.rawValue) [\(name)]: accent/onAccent contrast too low "
                        + "(\(String(format: "%.2f", luminanceGap(p.accent, p.onAccent))))")
            }

            // Text the user has to read, held to WCAG AA's 4.5:1 where it is really drawn: a
            // card, the window or Wave overlay behind it, and a button's or row's own tint.
            // `accentDeep` is "Grant" and "Speaking...", `inkFaint` the grey explanations,
            // `warn` the warnings and "Transcribing...", `recording` "Recording..." and errors.
            let tint = OWTheme.tintOpacity
            let readable: [(String, UInt32, String, UInt32)] = [
                ("inkSoft", p.inkSoft, "surface", p.surface),
                ("inkSoft", p.inkSoft, "page", p.page),
                ("inkSoft", p.inkSoft, "a button", mix(p.pillFill, over: p.surface, 0.7)),
                ("inkFaint", p.inkFaint, "surface", p.surface),
                ("inkFaint", p.inkFaint, "page", p.page),
                ("accentDeep", p.accentDeep, "surface", p.surface),
                ("accentDeep", p.accentDeep, "page", p.page),
                ("accentDeep", p.accentDeep, "its own tint", mix(p.accentDeep, over: p.surface, tint)),
                ("warn", p.warn, "surface", p.surface),
                ("warn", p.warn, "page", p.page),
                ("warn", p.warn, "its own tint", mix(p.warn, over: p.surface, tint)),
                ("recording", p.recording, "surface", p.surface),
                ("recording", p.recording, "page", p.page),
            ]
            for (text, color, place, background) in readable {
                let ratio = contrastRatio(color, background)
                if ratio < 4.5 {
                    failures.append(
                        "OWTheme.\(theme.rawValue) [\(name)]: \(text) on \(place) is "
                            + "\(String(format: "%.2f", ratio)):1, below the 4.5:1 needed for text")
                }
            }

            // The overlay's glass face (2.2.0): text and marks sit on plates of the page colour
            // that let the backdrop through. Held over the two extremes a backdrop can be.
            for (behind, backdrop) in [("black", UInt32(0x000000)), ("white", UInt32(0xFFFFFF))] {
                let textPlate = mix(p.page, over: backdrop, OverlayFace.textPlateOpacity)
                let casing = mix(p.page, over: backdrop, OverlayFace.casingOpacity)
                let marks: [(String, UInt32, String, UInt32, Double)] = [
                    ("ink", p.ink, "the overlay's text plate", textPlate, 4.5),
                    ("accentDeep", p.accentDeep, "the wave's casing", casing, 3),
                    ("inkSoft", p.inkSoft, "the wave's casing", casing, 3),
                ]
                for (mark, color, place, background, needed) in marks {
                    let ratio = contrastRatio(color, background)
                    if ratio < needed {
                        failures.append(
                            "OWTheme.\(theme.rawValue) [\(name)]: \(mark) on \(place) over \(behind) is "
                                + "\(String(format: "%.2f", ratio)):1, below \(needed):1")
                    }
                }
            }
        }
    }

    // Labels are user-facing and must be distinct + non-empty.
    let labels = OWTheme.allCases.map(\.label)
    if Set(labels).count != labels.count { failures.append("OWTheme labels are not unique") }
    if labels.contains(where: \.isEmpty) { failures.append("OWTheme has an empty label") }
    if OWTheme.allCases.contains(where: { $0.summary.isEmpty }) {
        failures.append("OWTheme has an empty summary")
    }

    return failures
}

/// `color` drawn at `opacity` over an opaque `background`, as 0xRRGGBB.
private func mix(_ color: UInt32, over background: UInt32, _ opacity: Double) -> UInt32 {
    [16, 8, 0].reduce(UInt32(0)) { result, shift in
        let c = Double((color >> UInt32(shift)) & 0xFF), b = Double((background >> UInt32(shift)) & 0xFF)
        return result | UInt32((c * opacity + b * (1 - opacity)).rounded()) << UInt32(shift)
    }
}

/// Relative-luminance difference between two 0xRRGGBB colours, 0…1.
private func luminanceGap(_ a: UInt32, _ b: UInt32) -> Double {
    abs(relativeLuminance(a) - relativeLuminance(b))
}

/// WCAG contrast ratio between two 0xRRGGBB colours, 1…21.
private func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    let la = relativeLuminance(a), lb = relativeLuminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}

private func relativeLuminance(_ hex: UInt32) -> Double {
    func channel(_ raw: UInt32) -> Double {
        let c = Double(raw) / 255.0
        return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    let r = channel((hex >> 16) & 0xFF)
    let g = channel((hex >> 8) & 0xFF)
    let b = channel(hex & 0xFF)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
