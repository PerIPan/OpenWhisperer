import Foundation
import OpenWhispererKit

/// The Pi extension is a *copy* in `~/.pi/agent/extensions/`, made on Connect. Before this, an
/// upgrade never refreshed it: an old copy kept the 31-language map and the first-character
/// personas, so a `tts_language` pin `pl` still told the model to write Polish, which Heart then
/// read. At launch, a connected copy that differs from the bundled one is replaced.
func piExtensionCopyFailures() -> [String] {
    var failures: [String] = []
    let new = Data("export default function (pi) { /* 2.1 */ }".utf8)
    let old = Data("export default function (pi) { /* 2.0.9 */ }".utf8)
    let cases: [(String, Data?, Data?, Bool)] = [
        ("an older copy is installed", old, new, true),
        ("the same copy is installed", new, new, false),
        ("Pi is not connected (no copy)", nil, new, false),
        ("the bundle has none (swift run)", old, nil, false),
        ("the bundle's copy is empty", old, Data(), false),
    ]
    for (label, installed, bundled, want) in cases
    where PiExtensionCopy.isStale(installed: installed, bundled: bundled) != want {
        failures.append("PiExtensionCopy.isStale [\(label)]: expected \(want)")
    }
    return failures
}
