import Foundation

/// Loads OmicronLab's official autodict.dct file (exact format from Windows Avro Keyboard).
/// Includes O(log n) sorted prefix lookup so multi-char emoticons (`:)`, `:-D`) and
/// hyphenated AutoCorrect entries (`e-mail`, `semi-final`, `check-post`) compose cleanly.
final class AvroAutoCorrect {
    static let shared = AvroAutoCorrect()
    private(set) var entries: [String: String] = [:]
    private var sortedKeys: [String] = []
    private var sortedLowerKeys: [String] = []

    // Local aliases use the same phonetic notation as autodict.dct.
    // Keep the bundled dictionary intact and give its exact keys precedence.
    private static let aliases = [
        "achhi": "achi",
        "achho": "achO",
        "acho": "achO",
        "akhon": "ekhon",
        "bari": "baRi",
        "bhalo": "bhalO",
        "bhalobasha": "bhalObasa",
        "bhalobashi": "bhalObasi",
        "bhalobasi": "bhalObasi",
        "bhasha": "bhaSha",
        "boro": "boRO",
        "brishti": "brriShTi",
        "bristi": "brriShTi",
        "chhilo": "chilo",
        "cholo": "colO",
        "dhonnobad": "dhonyobad",
        "ekhono": "ekhonO",
        "ekta": "ek`Ta",
        "eta": "eTa",
        "gaan": "gan",
        "jabo": "zabO",
        "jachhi": "zacchi",
        "jai": "zai",
        "jei": "zei",
        "kono": "kOnO",
        "kothay": "kOthay",
        "manush": "manuSh",
        "manusher": "manuSher",
        "naam": "nam",
        "raat": "rat",
        "she": "se",
        "shiksha": "shikkha",
        "shob": "sob",
        "shobai": "sobai",
        "shomoy": "somoy",
        "shonar": "sOnar",
        "shurjo": "sUrrzo",
        "somossa": "somosya",
        "thik": "Thik",
        "tomake": "tOmake",
        "tomar": "tOmar",
        "valo": "valO",
        "valobasha": "valObasa",
        "valobashi": "valObasi",
    ]

    private init() {
        loadDictionary()
    }

    private func loadDictionary() {
        guard let url = Bundle.main.url(forResource: "autodict", withExtension: "dct"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return
        }
        var dict = Self.aliases
        dict.reserveCapacity(2600)
        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("/") {
                continue
            }
            if let spaceIdx = line.firstIndex(of: " ") {
                let firstPart = String(line[..<spaceIdx])
                let secondStart = line.index(after: spaceIdx)
                let secondPart = String(line[secondStart...]).trimmingCharacters(in: .whitespaces)
                if !firstPart.isEmpty {
                    dict[firstPart] = secondPart
                }
            }
        }
        entries = dict
        sortedKeys = dict.keys.sorted()
        sortedLowerKeys = Array(Set(dict.keys.map { $0.lowercased() })).sorted()
    }

    func lookup(_ key: String) -> String? {
        return entries[key]
    }

    /// Returns true if any AutoCorrect key starts with `prefix` (exact or lowercased).
    /// Used by the input controller to allow continuing emoticons (`:)`, `:-D`) or
    /// hyphenated words (`e-mail`, `check-post`) without prematurely committing.
    func hasPrefix(_ prefix: String) -> Bool {
        if prefix.isEmpty { return false }
        if Self.sortedArray(sortedKeys, hasPrefix: prefix) {
            return true
        }
        return Self.sortedArray(sortedLowerKeys, hasPrefix: prefix.lowercased())
    }

    /// Returns true only if `prefix` matches an entry containing non-phonetic punctuation
    /// (prevents hijacking ordinary English/Bangla word boundaries like `a)` or `ami-`).
    func hasPunctuatedPrefix(_ prefix: String) -> Bool {
        if prefix.isEmpty { return false }
        return hasExactOrLowerPunctuatedPrefix(sortedKeys, prefix: prefix)
            || hasExactOrLowerPunctuatedPrefix(sortedLowerKeys, prefix: prefix.lowercased())
    }

    private func hasExactOrLowerPunctuatedPrefix(_ array: [String], prefix: String) -> Bool {
        var lo = 0
        var hi = array.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if array[mid] < prefix {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        while lo < array.count && array[lo].hasPrefix(prefix) {
            if array[lo].contains(where: { !$0.isLetter && !$0.isNumber && $0 != "." && $0 != ":" && $0 != "^" && $0 != "`" && $0 != "," && $0 != "$" }) {
                return true
            }
            lo += 1
        }
        return false
    }

    private static func sortedArray(_ array: [String], hasPrefix prefix: String) -> Bool {
        var lo = 0
        var hi = array.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if array[mid] < prefix {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo < array.count && array[lo].hasPrefix(prefix)
    }
}
