import OpenWhispererKit

/// Checks for `DictationDelivery.plan` — an empty text after a stripped trigger word.
func dictationDeliveryFailures() -> [String] {
    var failures: [String] = []
    func expect(_ text: String, submit: Bool, types: Bool, voiceTurn: Bool, enter: Bool, _ name: String) {
        let plan = DictationDelivery.plan(text: text, submit: submit)
        let want = DictationDelivery.Plan(typesText: types, writesVoiceTurn: voiceTurn, pressesEnter: enter)
        if plan != want {
            failures.append("DictationDelivery.\(name): plan(\(text.debugDescription), submit: \(submit)) -> \(plan); expected \(want)")
        }
    }

    // Normal dictation, with and without Auto-Submit.
    expect("hello world", submit: true, types: true, voiceTurn: true, enter: true, "textWithSubmit")
    expect("hello world", submit: false, types: true, voiceTurn: true, enter: false, "textWithoutSubmit")

    // A bare "send" with Auto-Submit: SubmitTrigger strips it to "". Nothing typed (the
    // accessibility write of "" deleted a selection), no voice_turn (hash of "" matches no
    // prompt), Enter as in 2.1.0.
    let bare = SubmitTrigger.process("Send.").cleaned
    if bare != "" { failures.append("DictationDelivery.bareSend: SubmitTrigger left \(bare.debugDescription)") }
    expect(bare, submit: true, types: false, voiceTurn: false, enter: true, "bareTriggerPressesEnterOnly")

    // Empty without a submit does nothing at all.
    expect("", submit: false, types: false, voiceTurn: false, enter: false, "emptyWithoutSubmit")
    return failures
}
