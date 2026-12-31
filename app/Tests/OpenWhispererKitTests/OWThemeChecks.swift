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
    for (raw, theme) in [("INK", OWTheme.ink), (" paper\n", .paper), ("Sky", .sky), (" AutoPaper ", .autoPaper)]
    where OWTheme.parse(raw) != theme {
        failures.append("OWTheme.parse did not normalise '\(raw)'")
    }
    // The four that left: read as the theme nearest to them, never as the default.
    for (raw, theme) in [("light", OWTheme.paper), ("champagne", .paper), ("dark", .ink), ("cream", .autoPaper), (" Dark\n", .ink)]
    where OWTheme.parse(raw) != theme {
        failures.append("OWTheme.parse('\(raw)') must be \(theme.label), the successor of a theme that is gone")
    }
    for raw in OWTheme.successors.keys where OWTheme(rawValue: raw) != nil {
        failures.append("OWTheme.successors names '\(raw)', which is a theme of the app")
    }
    for raw in [nil, "", "   ", "nonsense", "solarized"] {
        if OWTheme.parse(raw) != .default {
            failures.append("OWTheme.parse(\(raw ?? "nil")) should fall back to the default")
        }
    }
    // The owner was asked on 28 Dec 2026 "Want me to make Auto Glass the default in 2.3.0?" and
    // said "yes please".
    // It leads the picker too, before the two themes it is made of.
    if OWTheme.default != .autoGlass {
        failures.append("OWTheme.default must be .autoGlass (owner, 28 Dec 2026: \"yes please\")")
    }
    if Array(OWTheme.allCases.prefix(3)) != [.autoGlass, .lightGlass, .darkGlass] {
        failures.append("Auto Glass, Light Glass and Dark Glass must lead OWTheme.allCases, in this order: it is the picker's, and the default leads it")
    }
    // `parse` lowercases before it looks a value up: one with a capital is stored and never found.
    for theme in OWTheme.allCases where theme.rawValue != theme.rawValue.lowercased() {
        failures.append("OWTheme raw value '\(theme.rawValue)' must be lowercase: parse can never find it")
    }

    // A theme that follows the Mac has two palettes; every other one must hold its look, so its
    // two are the same.
    for theme in OWTheme.allCases {
        let differs = theme.palettes.light != theme.palettes.dark
        if differs != (theme.appearance == .followsSystem) {
            failures.append("OWTheme.\(theme.rawValue): its palettes must differ exactly when it follows the system appearance")
        }
        // The other half of a fixed theme: its windows take light or dark system controls and
        // labels, which must match the page they are on.
        let pageIsDark = relativeLuminance(theme.palettes.light.page) < 0.2
        if theme.appearance != .followsSystem, (theme.appearance == .dark) != pageIsDark {
            failures.append("OWTheme.\(theme.rawValue): appearance is \(theme.appearance), but its page is \(pageIsDark ? "dark" : "light")")
        }
        if theme.appearance == .followsSystem,
           relativeLuminance(theme.palettes.light.page) < 0.2 || relativeLuminance(theme.palettes.dark.page) >= 0.2 {
            failures.append("OWTheme.\(theme.rawValue): must have a light page for light and a dark one for dark")
        }
    }
    if OWTheme.allCases.filter({ $0.appearance == .followsSystem }) != [.autoGlass, .autoPaper] {
        failures.append("Auto Glass and Auto Paper, and no other theme, follow the Mac's light and dark setting")
    }
    if OWTheme.autoGlass.palettes.light != OWTheme.lightGlass.palettes.light
        || OWTheme.autoGlass.palettes.dark != OWTheme.darkGlass.palettes.dark {
        failures.append("Auto Glass must be Light Glass on a light Mac and Dark Glass on a dark one")
    }
    // The owner was asked on 31 Dec 2026 about "a Paper/Ink theme that follows the Mac", and said yes.
    if OWTheme.autoPaper.palettes.light != OWTheme.paper.palettes.light
        || OWTheme.autoPaper.palettes.dark != OWTheme.ink.palettes.dark {
        failures.append("Auto Paper must be Paper on a light Mac and Ink on a dark one")
    }
    if Array(OWTheme.allCases.dropFirst(3).prefix(3)) != [.autoPaper, .paper, .ink] {
        failures.append("Auto Paper, Paper and Ink must follow the three glass themes in OWTheme.allCases, in this order: it is the picker's")
    }
    if OWTheme.allCases.filter(\.isGlass) != [.autoGlass, .lightGlass, .darkGlass] {
        failures.append("Auto Glass, Light Glass and Dark Glass, and no other theme, are glass")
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

            // Text the user has to read, held to WCAG AA's 4.5:1 on solid surfaces: every theme
            // is drawn on them, a glass one with Reduce Transparency or Increase Contrast.
            for pair in textPairs(p, card: p.surface, page: p.page) where pair.ratio < 4.5 {
                failures.append("OWTheme.\(theme.rawValue) [\(name)]: \(pair.name) is "
                    + "\(String(format: "%.2f", pair.ratio)):1, below the 4.5:1 needed for text")
            }

            // The overlay's glass face (2.2.0): text and marks sit on plates of the page colour
            // that let the backdrop through. Held over the two extremes a backdrop can be.
            for (behind, backdrop) in [("black", UInt32(0x000000)), ("white", UInt32(0xFFFFFF))] {
                let textPlate = mix(p.page, over: backdrop, OverlayFace.textPlateOpacity)
                let casing = mix(p.page, over: backdrop, OverlayFace.casingOpacity)
                var marks: [(String, UInt32, String, UInt32, Double)] = [
                    ("ink", p.ink, "the overlay's text plate", textPlate, 4.5),
                    ("accentDeep", p.accentDeep, "the wave's casing", casing, 3),
                    ("inkSoft", p.inkSoft, "the wave's casing", casing, 3),
                    ("recording", p.recording, "the wave's casing", casing, 3),
                    ("speaking", p.speaking, "the wave's casing", casing, 3),
                ]
                // The same for whatever colour the wave takes, should the rule choose another.
                marks += OverlayWaveState.allCases.map {
                    ("the wave in state \($0)", p[keyPath: $0.colour], "its casing", casing, 3)
                }
                for (mark, color, place, background, needed) in marks {
                    let ratio = contrastRatio(color, background)
                    if ratio < needed {
                        failures.append(
                            "OWTheme.\(theme.rawValue) [\(name)]: \(mark) on \(place) over \(behind) is "
                                + "\(String(format: "%.2f", ratio)):1, below \(needed):1")
                    }
                }
            }
            // The bar that counts the pause of a Hands-Free recording, on its track: under the wave on the
            // themed face, and on LED Bars, Graph and Curtain. (On glass Wave's track is the casing, above.)
            let pause = OverlayWaveState.recording.colour
            if contrastRatio(p[keyPath: pause], p.line) < 3 {
                failures.append("OWTheme.\(theme.rawValue) [\(name)]: the pause bar on its track is "
                    + "\(String(format: "%.2f", contrastRatio(p[keyPath: pause], p.line))):1, below 3:1")
            }
            // The dot in Settings → Dictation, whatever state it is in.
            for recorder in [OverlayBadge.Recorder.idle, .recording, .transcribing, .listening] {
                for reading in [false, true] {
                    let ratio = contrastRatio(p[keyPath: OverlayBadge.colour(recorder: recorder, reading: reading)], p.surface)
                    if ratio < 3 {
                        failures.append("OWTheme.\(theme.rawValue) [\(name)]: the state's sign on a card (\(recorder), reading \(reading)) is "
                            + "\(String(format: "%.2f", ratio)):1, below 3:1")
                    }
                }
            }
            // The badge's sign on its disc, and the bars on the themed face at full strength: both are
            // on the page colour itself. The fading old end of that face's gradient is not held.
            for (mark, color) in [("recording", p.recording), ("speaking", p.speaking)] where contrastRatio(color, p.page) < 3 {
                failures.append("OWTheme.\(theme.rawValue) [\(name)]: \(mark) on the page, as the badge and the themed face's bars have it, is "
                    + "\(String(format: "%.2f", contrastRatio(color, p.page))):1, below 3:1")
            }
            // The green of the wave is the theme's own: `live` wherever that is enough for thin bars, and
            // elsewhere the same green, no deeper than it has to be.
            let worst = [UInt32(0x000000), 0xFFFFFF].map { mix(p.page, over: $0, OverlayFace.casingOpacity) }
            func least(_ color: UInt32) -> Double { worst.map { contrastRatio(color, $0) }.min() ?? 0 }
            if least(p.live) >= 3 ? p.speaking != p.live : (least(p.speaking) > 3.15 || abs(hue(p.speaking) - hue(p.live)) > 3) {
                failures.append("OWTheme.\(theme.rawValue) [\(name)]: speaking must be live where live reaches 3:1 on the wave's casing "
                    + "(\(String(format: "%.2f", least(p.live)))), and elsewhere live's own green, at most 3.15:1 "
                    + "(\(String(format: "%.2f", least(p.speaking))), \(Int(hue(p.live))) and \(Int(hue(p.speaking))) degrees)")
            }
        }
    }

    // Who speaks, under the bars of LED Bars: a light line on the dark plate the style keeps on glass, in
    // every theme, and on the filled face the ink of what that face is filled with.
    for theme in OWTheme.allCases {
        for face in OverlayFace.allCases {
            let ground = face.ground(theme: theme)
            for (name, p) in [("light", ground.light), ("dark", ground.dark)] {
                let at = "LED Bars in \(theme.rawValue) [\(name)], \(face.rawValue)"
                let isLight = relativeLuminance(p.page) > 0.55
                if isLight, face == .glass {
                    failures.append("\(at): the ground must be dark, the bars' colours were made for it")
                }
                if face == .themed, p != (name == "light" ? theme.palettes.light : theme.palettes.dark) {
                    failures.append("\(at): the filled face must have the theme's own page")
                }
                // The bar that counts the pause stands under these bars too, on its own track.
                let pause = contrastRatio(p[keyPath: OverlayWaveState.recording.colour], p.line)
                if pause < 3 { failures.append("\(at): the pause bar on its track is \(String(format: "%.2f", pause)):1, below 3:1") }
                let opacity = face == .glass ? OverlayFace.analyzerPlateOpacity : OverlayFace.filledOpacity(lightPage: isLight)
                // Solid with Increase Contrast or Reduce Transparency.
                for (behind, backdrop, drawn) in [("black", UInt32(0x000000), opacity), ("white", 0xFFFFFF, opacity), ("nothing", 0, 1)] {
                    let ratio = contrastRatio(p.ink, mix(p.page, over: backdrop, drawn))
                    if ratio < 4.5 {
                        failures.append("\(at): the name's ink over \(behind) is \(String(format: "%.2f", ratio)):1, below the 4.5:1 needed for text")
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
    // The themes the explanation names by label, and what the summaries promise about the Mac.
    // The longest first, and each taken out once it was looked for: "Paper" is in "Auto Paper" too.
    var explanation = OWTheme.explanation
    for theme in OWTheme.allCases.sorted(by: { $0.label.count > $1.label.count })
    where theme.isGlass || theme.structure == .lines || theme.appearance == .followsSystem {
        if explanation.contains(theme.label) {
            explanation = explanation.replacingOccurrences(of: theme.label, with: "")
        } else {
            failures.append("OWTheme.explanation must name \(theme.label), as the picker does")
        }
    }
    // Under the summary, which speaks of what shows through: only while nothing does.
    for theme in OWTheme.allCases {
        for reduced in [false, true] {
            let note = theme.filledNote(reduceTransparency: reduced)
            let wanted = theme.isGlass && reduced ? "The windows are filled: Reduce Transparency is on in macOS." : nil
            if note != wanted {
                failures.append("OWTheme.\(theme.rawValue).filledNote(reduceTransparency: \(reduced)) is \(note ?? "nothing"), not \(wanted ?? "nothing")")
            }
        }
    }
    for theme in OWTheme.allCases {
        let follows = theme.summary.contains("as your Mac is set.")
        let stays = theme.summary.contains("whatever your Mac is set to.")
        if follows != (theme.appearance == .followsSystem) || stays == follows {
            failures.append("OWTheme.\(theme.rawValue): its summary must say whether it follows the Mac's light and dark setting")
        }
        if theme.summary.contains("only theme") {
            failures.append("OWTheme.\(theme.rawValue): two themes follow the Mac, none is the only one")
        }
    }

    return failures
}

/// The windows' surfaces (`OWSurfaces`): when they are see-through, and that every text can be read
/// on them whatever is behind the window.
func owSurfacesFailures() -> [String] {
    var failures: [String] = []

    for theme in OWTheme.allCases {
        for reduce in [false, true] {
            for contrast in [false, true] {
                let s = OWSurfaces(theme: theme, reduceTransparency: reduce, increaseContrast: contrast)
                let at = "OWSurfaces(\(theme.rawValue), reduce \(reduce), contrast \(contrast))"
                if s.isGlass != (theme.isGlass && !reduce) {
                    failures.append("\(at): glass only in a glass theme, and never with Reduce Transparency")
                }
                let solid = !s.isGlass || contrast
                for (name, drawn, set) in [("light", s.light, OWSurfaces.lightGlass), ("dark", s.dark, OWSurfaces.darkGlass)] {
                    if drawn.card != (solid ? 1 : set.card) || drawn.plate != (solid ? 1 : set.plate) {
                        failures.append("\(at) [\(name)]: cards and plates are solid outside glass and with Increase Contrast, see-through otherwise")
                    }
                    if drawn.wash != (s.isGlass ? set.wash : 1) {
                        failures.append("\(at) [\(name)]: the ground is the wash in a see-through window, and the solid page in every other")
                    }
                }
                if s.hasSeeThroughCards == solid {
                    failures.append("\(at): hasSeeThroughCards must say whether a card is see-through")
                }
            }
        }
    }
    for (glass, set) in [("lightGlass", OWSurfaces.lightGlass), ("darkGlass", OWSurfaces.darkGlass)] {
        for (name, value) in [("wash", set.wash), ("card", set.card), ("plate", set.plate)] where value <= 0 || value >= 1 {
            failures.append("OWSurfaces.\(glass): the \(name)'s opacity must be between 0 and 1, both excluded")
        }
    }

    // Held as if the glass did not blur, over the two extremes a desktop can be: the wash over the
    // desktop, then the card or the plate over the wash, then the button's or badge's own fill.
    for theme in OWTheme.allCases where theme.isGlass {
        for (name, p) in [("light", theme.palettes.light), ("dark", theme.palettes.dark)] {
            // What the system draws in the titlebar, and which opacities are taken: a fixed theme's
            // window is light or dark whatever the Mac is set to.
            let isDarkWindow = theme.appearance == .dark || (theme.appearance == .followsSystem && name == "dark")
            let opacity = isDarkWindow ? OWSurfaces.darkGlass : OWSurfaces.lightGlass
            for (behind, desktop) in [("black", UInt32(0x000000)), ("white", UInt32(0xFFFFFF))] {
                let wash = mix(p.page, over: desktop, opacity.wash)
                let card = mix(p.surface, over: wash, opacity.card)
                let plate = mix(p.page, over: wash, opacity.plate)
                let at = "OWTheme.\(theme.rawValue) [\(name)] over a \(behind) desktop"

                var pairs = textPairs(p, card: card, page: plate)
                // The titlebar's text is black at 85% in a light window, white in a dark one.
                let title = mix(isDarkWindow ? 0xFFFFFF : 0x000000, over: plate, 0.85)
                pairs += [
                    ("ink on a card", contrastRatio(p.ink, card)),
                    ("ink on a plate", contrastRatio(p.ink, plate)),
                    ("the window's title on its plate", contrastRatio(title, plate)),
                    ("ink on a picker", contrastRatio(p.ink, p.pickerBg)),
                    ("inkSoft on a hovered tab", contrastRatio(p.inkSoft, p.pillFill)),
                    ("onAccent on the selected tab", contrastRatio(p.onAccent, p.accent)),
                    ("recording on a button", contrastRatio(p.recording, mix(p.pillFill, over: card, 0.7))),
                    ("accentDeep on a permission row", contrastRatio(p.accentDeep, mix(p.warn, over: card, 0.10))),
                    ("ink on an error badge", contrastRatio(p.ink, mix(p.recording, over: card, 0.14))),
                ]
                for pair in pairs where pair.ratio < 4.5 {
                    failures.append("\(at): \(pair.name) is \(String(format: "%.2f", pair.ratio)):1, below the 4.5:1 needed for text")
                }
                // Signs without words: a tick, a warning triangle, the icons beside a title, and
                // the edge of an empty checkbox, which is all there is of it.
                for (mark, color) in [("live", p.live), ("warn", p.warn), ("recording", p.recording),
                                      ("inkFaint", p.inkFaint), ("checkboxBorder", p.checkboxBorder)] {
                    let ratio = contrastRatio(color, card)
                    if ratio < 3 {
                        failures.append("\(at): the sign in \(mark) on a card is \(String(format: "%.2f", ratio)):1, below 3:1")
                    }
                }
            }
        }
    }
    return failures
}

/// The themes whose windows are one flat page with lines (`OWTheme.structure`): which they are, and that
/// what has no card under it can still be read and seen.
func owStructureFailures() -> [String] {
    var failures: [String] = []
    if OWTheme.allCases.filter({ $0.structure == .lines }) != [.autoPaper, .paper, .ink] {
        failures.append("Auto Paper, Paper and Ink, and no other theme, are drawn with lines in place of cards")
    }
    for theme in OWTheme.allCases where theme.structure == .lines {
        // On glass a text needs a card or a plate under it, and lines are neither.
        if theme.isGlass { failures.append("OWTheme.\(theme.rawValue): a theme of lines can't be glass, its text would stand on the desktop") }
        for (name, p) in [("light", theme.palettes.light), ("dark", theme.palettes.dark)] {
            let at = "OWTheme.\(theme.rawValue) [\(name)]"
            // One page: a card, a list or a field of another colour would be a box again.
            if p.surface != p.page || p.pickerBg != p.page {
                failures.append("\(at): page, surface and pickerBg must be one colour, the flat page")
            }
            let isDark = relativeLuminance(p.page) < 0.2
            // The titlebar's text is black at 85% in a light window, white in a dark one.
            let title = mix(isDark ? 0xFFFFFF : 0x000000, over: p.pillFill, 0.85)
            var pairs: [(String, Double, Double)] = [
                ("ink on the strip of tabs", contrastRatio(p.ink, p.pillFill), 4.5),
                ("inkFaint on the strip", contrastRatio(p.inkFaint, p.pillFill), 4.5),
                ("the window's title on its strip", contrastRatio(title, p.pillFill), 4.5),
                ("onAccent on the button for the next step", contrastRatio(p.onAccent, p.accent), 4.5),
                ("ink on an error badge", contrastRatio(p.ink, mix(p.recording, over: p.page, OWTheme.tintOpacity)), 4.5),
                // Signs: a tick in the margin, and the edge of an empty checkbox or of a field.
                ("live on the page", contrastRatio(p.live, p.page), 3),
                ("checkboxBorder on the page", contrastRatio(p.checkboxBorder, p.page), 3),
            ]
            // Every button is the same grey, a darker one while it is held down, and what it is for is said by
            // the colour of its words. On the strip, inkSoft is a tab, accentDeep the line under the selected one
            // and warn the attention dot.
            for (word, color) in [("inkSoft", p.inkSoft), ("accentDeep", p.accentDeep), ("warn", p.warn), ("recording", p.recording)] {
                pairs.append(("\(word) on a button and on the strip", contrastRatio(color, p.pillFill), 4.5))
                pairs.append(("\(word) on a button held down", contrastRatio(color, p.line), 4.5))
            }
            for (pair, ratio, needed) in pairs where ratio < needed {
                failures.append("\(at): \(pair) is \(String(format: "%.2f", ratio)):1, below \(needed):1")
            }
        }
    }
    return failures
}

/// The text the user has to read, where it is really drawn: a card, the window behind it, a
/// button's or row's own tint. `accentDeep` is "Grant" and "Speaking...", `inkFaint` the grey
/// explanations, `warn` the warnings and "Transcribing...", `recording` "Recording..." and errors.
private func textPairs(_ p: OWPalette, card: UInt32, page: UInt32) -> [(name: String, ratio: Double)] {
    let tint = OWTheme.tintOpacity
    let pairs: [(String, UInt32, String, UInt32)] = [
        ("inkSoft", p.inkSoft, "surface", card),
        ("inkSoft", p.inkSoft, "page", page),
        ("inkSoft", p.inkSoft, "a button", mix(p.pillFill, over: card, 0.7)),
        ("inkFaint", p.inkFaint, "surface", card),
        ("inkFaint", p.inkFaint, "page", page),
        ("accentDeep", p.accentDeep, "surface", card),
        ("accentDeep", p.accentDeep, "page", page),
        ("accentDeep", p.accentDeep, "its own tint", mix(p.accentDeep, over: card, tint)),
        ("warn", p.warn, "surface", card),
        ("warn", p.warn, "page", page),
        ("warn", p.warn, "its own tint", mix(p.warn, over: card, tint)),
        ("recording", p.recording, "surface", card),
        ("recording", p.recording, "page", page),
    ]
    return pairs.map { (name: "\($0.0) on \($0.2)", ratio: contrastRatio($0.1, $0.3)) }
}

/// The hue of a 0xRRGGBB colour, in degrees.
private func hue(_ hex: UInt32) -> Double {
    let r = Double((hex >> 16) & 0xFF), g = Double((hex >> 8) & 0xFF), b = Double(hex & 0xFF)
    let high = max(r, g, b), spread = high - min(r, g, b)
    guard spread > 0 else { return 0 }
    let sixth = high == r ? (g - b) / spread : high == g ? 2 + (b - r) / spread : 4 + (r - g) / spread
    return (sixth * 60 + 360).truncatingRemainder(dividingBy: 360)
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
