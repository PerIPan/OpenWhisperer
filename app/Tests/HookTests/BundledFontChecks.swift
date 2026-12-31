import CoreText
import Foundation

/// The app's fonts. A name that is not found is never reported: SwiftUI draws the text in the system's
/// font, and the app builds, starts and passes every other check. So the names are held against the
/// files here, and the files against what is registered and what is copied into the app.
func bundledFontFailures() -> [String] {
    var failures: [String] = []
    let app = Hook.repoRoot.appendingPathComponent("app")
    let resources = app.appendingPathComponent("Resources")
    let sources = swiftFiles(in: app.appendingPathComponent("Sources/OpenWhisperer"))
    let theme = sources.first { $0.name == "Theme.swift" }?.code ?? ""
    let dmg = (try? String(contentsOf: app.appendingPathComponent("build-dmg.sh"), encoding: .utf8)) ?? ""
    let notices = (try? String(contentsOf: Hook.repoRoot.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)) ?? ""

    let files = Set((try? FileManager.default.contentsOfDirectory(atPath: resources.path))?.filter { $0.hasSuffix(".ttf") || $0.hasSuffix(".otf") } ?? [])
    let registered = Set(captures(#"for resource in \[([^\]]*)\]"#, in: theme).flatMap { captures(#""([^"]+)""#, in: $0[0]) }.map { $0[0] + ".ttf" })
    let copied = Set(captures(#"\ncp "\$SCRIPT_DIR/Resources/([^"/]+\.[ot]tf)" "\$APP_BUNDLE/Contents/Resources/"(?=\n)"#, in: dmg).map { $0[0] })
    if files.isEmpty { failures.append("no font in app/Resources: the font check reads nothing") }
    if registered != files { failures.append("registerBundledFonts registers \(registered.sorted()), app/Resources holds \(files.sorted())") }
    if copied != files { failures.append("build-dmg.sh copies \(copied.sorted()), app/Resources holds \(files.sorted())") }

    // What the files really hold: the families, and whose font it is. A licence of another font, or a row that
    // names another one, is found by the project's name. Not by the whole line: Fraunces' file says 2020 and
    // its licence 2018.
    let folder = resources.appendingPathComponent("licenses")
    let licences = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    var held: Set<String> = []
    for name in files.sorted() {
        let found = CTFontManagerCreateFontDescriptorsFromURL(resources.appendingPathComponent(name) as CFURL) as? [CTFontDescriptor] ?? []
        held.formUnion(found.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String })
        let copyright = found.first.flatMap { CTFontCopyName(CTFontCreateWithFontDescriptor($0, 12, nil), kCTFontCopyrightNameKey) as String? } ?? ""
        guard let project = captures(#"The (.+? Project Authors)"#, in: copyright).first?.first else {
            failures.append("\(name) doesn't say whose font it is (\"\(copyright)\"): its licence can't be checked")
            continue
        }
        let own = licences.filter { (try? String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8))?.contains(project) == true }
        let row = notices.components(separatedBy: "\n").first { $0.contains("`Contents/Resources/\(name)`") } ?? ""
        if own.count != 1 || !row.contains(project) || !row.contains("`\(own[0])`") {
            failures.append("\(name) is by \"\(project)\": one file in Resources/licenses must hold that name (\(own.sorted())), and its row in THIRD_PARTY_NOTICES.md must name both")
        }
    }
    let asked = Set(captures(#"static let (?:sans|serifFace) = "([^"]+)""#, in: theme).map { $0[0] })
    if asked.count != 2 || asked != held {
        failures.append("OWFont asks for the families \(asked.sorted()), the files hold \(held.sorted()): the text would be drawn in the system's font")
    }

    // The picture modes ask for the two families, not for a name written into a helper.
    for call in captures(#"\.custom\(([^,)]*)"#, in: theme) where !["sans", "serifFace"].contains(call[0]) {
        failures.append("OWFont draws in .custom(\(call[0]), …): only its constants sans and serifFace are held against the files")
    }
    failures += overlayLigatureFailures(theme: theme, overlay: sources.first { $0.name == "TranscriptionOverlay.swift" }?.code ?? "", folder: resources)

    for (name, code) in sources {
        if name != "Theme.swift", code.contains(".custom(") {
            failures.append("\(name) names a font: OWFont does that, so that a change of font reaches every text")
        }
        // A text in a style or a size of the system's is in the system's font, also behind other modifiers.
        // A symbol may have one, and what may be monospaced is said below.
        let flat = oneSpaced(code)
        let inBrackets = (1...6).reduce(#"\([^()]*\)"#) { inner, _ in #"\((?:[^()]|\#(inner))*\)"# }   // and brackets in it
        for pattern in [#"(\.font\(\.(?:body|callout|caption2?|headline|subheadline|footnote|largeTitle|title[23]?)\))"#,
                        #"(\bText\#(inBrackets)(?: ?\.\w+\#(inBrackets))* ?\.font\(\.system\((?:size:|\.\w+\)))"#] where !captures(pattern, in: flat).isEmpty {
            failures.append("\(name) draws a text in the system's font: OWFont has a helper for each kind of text")
        }
        // What may be monospaced without being a value: a list the user types, and lines to copy.
        if !["Theme.swift", "VocabularyWindow.swift", "ConfigManager.swift"].contains(name), code.contains("onospaced") {
            failures.append("\(name) sets a monospaced face: a value takes OWFont.value(), which decides for all of them")
        }
    }
    // SwiftUI says nothing about a font that isn't there, so the picture modes must.
    for name in ["SnapshotHome.swift", "OverlaySnapshotMode.swift"]
    where !oneSpaced(sources.first { $0.name == name }?.code ?? "").contains("registerBundledFonts() if let missing = OWFont.missingNote {") {
        failures.append("\(name) must end with an error when a font is missing (OWFont.missingNote), right after it has registered them")
    }
    // Through 2.3.0 the text font was Outfit.
    let others = [("app/build-dmg.sh", dmg), ("THIRD_PARTY_NOTICES.md", notices)] + sources.map { ("\($0.name)", $0.code) }
    for (name, text) in others where text.contains("Outfit") { failures.append("\(name) still names Outfit, which the app no longer has") }
    for name in licences + files where name.hasPrefix("Outfit") { failures.append("app/Resources still holds \(name)") }
    return failures
}

/// Hanken Grotesk joins "->" and "<-" into arrows. The overlay shows what was typed, so its font leaves that out:
/// with the very feature that `OWFont.overlay` asks for, each of the two is still two glyphs, in the font's own file.
private func overlayLigatureFailures(theme: String, overlay: String, folder: URL) -> [String] {
    let body = oneSpaced(functionBody(named: "overlay", in: theme) ?? "")
    let feature = captures(#"\[NSFontDescriptor\.FeatureKey\(rawValue: kCTFontOpenTypeFeatureTag as String\): "(\w{4})", "#
        + #"NSFontDescriptor\.FeatureKey\(rawValue: kCTFontOpenTypeFeatureValue as String\): (\d+)\]"#, in: body)
    guard feature.count == 1, let value = Int(feature[0][1]), body.contains("return Font(CTFontCreateWithFontDescriptor(plain as CTFontDescriptor, size, nil))") else {
        return ["OWFont.overlay must switch a feature of the font off and return that font: with its ligatures a dictated \"->\" is drawn as an arrow"]
    }
    var failures: [String] = []
    if !captures(#"(OWFont\.(?!overlay\()\w+)"#, in: overlay).isEmpty || !overlay.contains("OWFont.overlay(") {
        failures.append("TranscriptionOverlay's texts must take OWFont.overlay: the other fonts draw \"->\" as an arrow")
    }
    let file = folder.appendingPathComponent("HankenGrotesk-wght.ttf")
    guard let face = (CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])?.first else {
        return failures + ["Hanken Grotesk was not read: whether the overlay draws arrows is not checked"]
    }
    let setting = [kCTFontOpenTypeFeatureTag: feature[0][0], kCTFontOpenTypeFeatureValue: value] as CFDictionary
    let plain = CTFontDescriptorCreateCopyWithAttributes(face, [kCTFontFeatureSettingsAttribute: [setting]] as CFDictionary)
    for text in ["->", "<-"] {
        let words = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithFontDescriptor(plain, 12, nil)])
        let glyphs = CTLineGetGlyphCount(CTLineCreateWithAttributedString(words))
        if glyphs != 2 { failures.append("the overlay draws \"\(text)\" as \(glyphs) glyph, not as the two characters that were typed: OWFont.overlay must leave out the font's ligatures (liga 0)") }
    }
    return failures
}
