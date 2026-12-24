import OpenWhispererKit

/// Checks for `SentenceSplitter.split` — chunking spoken text for pipelined TTS synthesis.
/// Returns a list of human-readable failures (empty = all passed).
func sentenceSplitterFailures() -> [String] {
    var failures: [String] = []

    func expect(_ input: String, _ expected: [String], _ name: String) {
        let r = SentenceSplitter.split(input)
        if r != expected {
            failures.append(
                "SentenceSplitter.\(name): split(\(input.debugDescription)) -> "
                + "\(r); expected \(expected)"
            )
        }
    }

    expect("", [], "empty")
    expect("   \n  ", [], "whitespaceOnly")
    expect("Fixed the login bug.", ["Fixed the login bug."], "single")
    expect(
        "Fixed the login bug. Deployed to staging. All tests pass.",
        ["Fixed the login bug.", "Deployed to staging.", "All tests pass."],
        "threeSentences")
    expect(
        "The release is v1.4.2 and it works.",
        ["The release is v1.4.2 and it works."],
        "versionNoSplit")
    expect("Pi is about 3.14 today.", ["Pi is about 3.14 today."], "decimalNoSplit")
    expect(
        "Check the docs, e.g. the README, for the details.",
        ["Check the docs, e.g. the README, for the details."],
        "abbrevNoSplit")
    expect(
        "Hi. I fixed the bug and shipped it.",
        ["Hi. I fixed the bug and shipped it."],
        "tinyLeadingFragmentMerge")
    expect(
        "First line here.\nSecond line follows.",
        ["First line here.", "Second line follows."],
        "newlineSplit")
    expect("Does it work? Yes it does!", ["Does it work?", "Yes it does!"], "questionExclaim")
    expect("no terminal punctuation here", ["no terminal punctuation here"], "noPunctuation")
    expect("  Leading and trailing spaces.  ", ["Leading and trailing spaces."], "trimmed")

    // A list item's number starts its item: through 2.1.1 it was spoken at the end of the item
    // before it ("Run the tests. Two.").
    expect(
        "1. Run the tests.\n2. Push the branch.\n3. Open a pull request.",
        ["1. Run the tests.", "2. Push the branch.", "3. Open a pull request."],
        "numberedLines")
    expect(
        "1. Run the tests. 2. Push the branch.",
        ["1. Run the tests.", "2. Push the branch."],
        "numberedInline")
    expect(
        "Three things: 1. tests, 2. docs, 3. release.",
        ["Three things: 1. tests, 2. docs, 3. release."],
        "numberedAfterColonAndComma")
    expect("1. apples 2. oranges 3. pears", ["1. apples 2. oranges 3. pears"], "numberedWithoutPunctuation")
    expect(
        "Do this first.\n1.\nRun the tests.",
        ["Do this first.", "1. Run the tests."],
        "numberOnItsOwnLine")
    expect("How many failed?\n5.", ["How many failed? 5."], "numberLast")
    expect("It took 5. Then it was done.", ["It took 5.", "Then it was done."], "numberEndsSentence")
    expect("Use Node 24. Then install.", ["Use Node 24.", "Then install."], "versionEndsSentence")
    // Initials end a sentence only when the next word starts one.
    expect("The U.S. and U.K. builds are done.", ["The U.S. and U.K. builds are done."], "initials")
    expect("Meet at 9 a.m. sharp.", ["Meet at 9 a.m. sharp."], "initialsTime")
    expect("It ships in the U.S. Then we rest.", ["It ships in the U.S.", "Then we rest."], "initialsEndSentence")

    return failures
}
