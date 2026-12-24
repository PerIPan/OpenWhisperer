import OpenWhispererKit

/// Checks for `SubmitTrigger.process`: a trigger goes only where it stands apart, and every
/// other text comes back exactly as it was.
/// Returns a list of human-readable failures (empty = all passed).
func submitTriggerFailures() -> [String] {
    var failures: [String] = []

    func expect(_ input: String, cleaned: String, didMatch: Bool, _ name: String) {
        let r = SubmitTrigger.process(input)
        if r.cleaned != cleaned || r.didMatch != didMatch {
            failures.append(
                "SubmitTrigger.\(name): process(\(input.debugDescription)) -> "
                + "(\(r.cleaned.debugDescription), \(r.didMatch)); "
                + "expected (\(cleaned.debugDescription), \(didMatch))"
            )
        }
    }
    func strips(_ input: String, to cleaned: String, _ name: String) {
        expect(input, cleaned: cleaned, didMatch: true, name)
    }
    func keeps(_ input: String, _ name: String) {
        expect(input, cleaned: input, didMatch: false, name)
    }

    // The whole utterance.
    for alone in ["submit", "Send.", "enter", "Send it!", "go ahead", " Submit… ", "SEND"] {
        strips(alone, to: "", "alone")
    }

    // A sentence of its own.
    strips("Fix the bug. Send.", to: "Fix the bug.", "ownSentence")
    strips("Is it ready? Send it.", to: "Is it ready?", "ownSentence")
    strips("Fix the bug! Submit", to: "Fix the bug!", "ownSentence")
    strips("I am not sure… Go ahead.", to: "I am not sure…", "ownSentence")
    strips("Fix the bug\nenter", to: "Fix the bug", "ownLine")
    strips("修复这个错误。send", to: "修复这个错误。", "ownSentenceWithoutSpace")

    // After a comma, "go ahead" excepted.
    strips("Fix the bug, send.", to: "Fix the bug", "afterComma")
    strips("Fix the bug, Send it", to: "Fix the bug", "afterComma")
    strips("Fix the bug, submit!", to: "Fix the bug", "afterComma")
    keeps("Yes, go ahead.", "goAheadAfterComma")

    // The end of an ordinary word (typed as "c", "Please re", "à implém" through 2.1.1).
    for sentence in ["Move the button to the center.", "Fix the presenter", "Please resend.", "presubmit",
                     "Please resend it.", "Go to the Help Center.", "Watch the cargo ahead",
                     "Voilà la fonction à implémenter.", "Opdater alle dokumenter.", "Es kostet tausend.",
                     "Center", "Fix the bug, recenter", "First sentence. Center"] {
        keeps(sentence, "endOfAnotherWord")
    }

    // A real last word.
    for sentence in ["Which file should I send?", "Don't send", "Is the form ready to submit?",
                     "Then press enter.", "Let's go ahead.", "type this and submit",
                     "draft the email send it", "please send it.", "I will send the file",
                     "Call socket.send", "hello world", "  hello there submit  ", ""] {
        keeps(sentence, "realLastWord")
    }

    return failures
}
