import Foundation

/// Settings → Advanced → Delete models must leave the server running again.
///
/// Through 2.1.1 it stopped the server and never started it, so every agent's `speak` failed until
/// the app was started again; and the voice still counted its deleted files as checked, so the
/// first reply after that was lost. The app target is not unit-testable here, so the order of the
/// steps is checked in its source, comments stripped.
func deleteModelsFailures() -> [String] {
    let file = Hook.repoRoot.appendingPathComponent("app/Sources/OpenWhisperer/ServerManager.swift")
    guard let text = try? String(contentsOf: file, encoding: .utf8),
          let body = functionBody(named: "deleteModels", in: swiftCodeOnly(text)) else {
        return ["ServerManager.deleteModels() not found at \(file.path)"]
    }
    let steps = ["stopAll()", "tts.forgetFiles()", "ModelStorage.deleteAll()", "startAll()"]
    let places = steps.compactMap { body.range(of: $0)?.lowerBound }
    guard places.count == steps.count, places == places.sorted() else {
        return ["ServerManager.deleteModels() must run these in this order: \(steps.joined(separator: ", "))"]
    }
    return []
}
