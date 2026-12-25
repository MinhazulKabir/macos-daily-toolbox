import Foundation

/// One uncommitted word. Keep its spelling and selection independent of the
/// host application's marked text and the floating macOS suggestion panel.
final class AvroComposition {
    private let parser = AvroPhoneticParser()
    private(set) var rawInput = ""
    private(set) var candidates: [String] = []
    private(set) var selectedIndex = 0
    private var word = ""

    var selectedText: String {
        candidates.indices.contains(selectedIndex) ? candidates[selectedIndex] : parser.convert(rawInput)
    }

    func moveSelection(backward: Bool) {
        guard !candidates.isEmpty else { return }
        let delta = backward ? candidates.count - 1 : 1
        selectedIndex = (selectedIndex + delta) % candidates.count
    }

    func shouldCommit(before key: Character) -> Bool {
        if rawInput.count >= 128 { return true }
        // Comma/dari followed immediately by another word starts a fresh lookup.
        // An abbreviation, a decimal or a double comma belongs to the same token.
        return word != rawInput && (key.isLetter || key.isNumber)
    }

    func accepts(_ key: Character) -> Bool {
        if key.isLetter || key.isNumber || ".:^`,$".contains(key) { return true }
        return !rawInput.isEmpty && AvroSettings.shared.autoCorrectEnabled &&
            AvroAutoCorrect.shared.hasPunctuatedPrefix(rawInput + String(key))
    }

    func append(_ key: Character) {
        rawInput.append(key)
        refresh()
    }

    func backspace() {
        guard !rawInput.isEmpty else { return }
        rawInput.removeLast()
        refresh()
    }

    func refresh() {
        parser.autoCorrectEnabled = AvroSettings.shared.autoCorrectEnabled
        parser.enableJoNukta = AvroSettings.shared.enableJoNukta
        let previousWord = word
        word = rawInput
        var punctuation = ""
        if let start = rawInput.firstIndex(where: { $0 == "." || $0 == "," }),
           start != rawInput.startIndex, rawInput[..<start].allSatisfy({ $0.isLetter }),
           !(parser.autoCorrectEnabled && AvroAutoCorrect.shared.hasPrefix(rawInput)) {
            let tail = rawInput[start...]
            if tail == "," || tail == ".`" || tail.allSatisfy({ $0 == "." }) {
                word = String(rawInput[..<start])
                punctuation = parser.convertPhoneticOnly(String(tail))
            }
        }

        candidates = AvroDictionaryEngine.shared.suggest(
            for: word,
            phoneticResult: parser.convert(word),
            phoneticPure: parser.convertPhoneticOnly(word)
        ).map { $0 + punctuation }
        if previousWord != word || !candidates.indices.contains(selectedIndex) {
            selectedIndex = 0
        }
    }

    func reset() {
        rawInput = ""
        word = ""
        candidates = []
        selectedIndex = 0
    }
}
