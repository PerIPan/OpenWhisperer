import Foundation

/// Every way the app loads the speech model says where its audio encoder runs.
///
/// WhisperKit's own default is the Neural Engine. On an M6 that starts a compile that runs for
/// more than 15 minutes and fills the disk (2026-12-24), so one load without `computeOptions`,
/// the download path included, is enough to break those Macs. The rule itself is
/// `STTModelChoice.encoderNeedsGPU` (Kit, tested there); this holds the source to it.
func speechModelLoadFailures() -> [String] {
    var failures: [String] = []
    let sources = Hook.repoRoot.appendingPathComponent("app/Sources")
    var code = ""
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    while let url = files?.nextObject() as? URL {
        guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
        code += swiftCodeOnly(source) + "\n"
    }

    let configs = callArguments(of: "WhisperKitConfig", in: code)
    if configs.isEmpty { failures.append("no WhisperKitConfig( found in app/Sources") }
    for config in configs where !config.contains("computeOptions: compute") {
        failures.append("a WhisperKitConfig without `computeOptions: compute`: \(config)")
    }
    for call in callArguments(of: "WhisperKit", in: code) where call != "config" {
        failures.append("WhisperKit must be made from a config that sets the compute units: WhisperKit(\(call))")
    }
    let units = callArguments(of: "ModelComputeOptions", in: code)
    if units != ["audioEncoderCompute: gpu ? .cpuAndGPU : nil"] || !code.contains("let gpu = encoderNeedsGPU(choice)") {
        failures.append("the audio encoder's unit must come from STTModelChoice.encoderNeedsGPU: \(units)")
    }
    return failures
}

/// The arguments of every call `name(` in `code`, declarations left out.
private func callArguments(of name: String, in code: String) -> [String] {
    var found: [String] = []
    var from = code.startIndex
    while let call = code.range(of: #"(?<!func )\b"# + name + #"\("#, options: .regularExpression,
                                range: from..<code.endIndex) {
        var depth = 1
        var index = call.upperBound
        while index < code.endIndex, depth > 0 {
            if code[index] == "(" { depth += 1 }
            if code[index] == ")" { depth -= 1 }
            index = code.index(after: index)
        }
        found.append(String(code[call.upperBound..<index].dropLast()).trimmingCharacters(in: .whitespacesAndNewlines))
        from = call.upperBound
    }
    return found
}
