import Foundation
import SQLite3

/// High-accuracy phonetic dictionary + suffix engine backed by OmicronLab's Database.db3
/// (159k+ Bangla words across 47 letter tables + 749 Suffix rules).
///
/// Key improvements over naive LIKE queries:
/// - Lazy per-table in-memory phonetic skeleton index (O(1) lookup, zero LIMIT 60 truncation)
/// - Handles Avro-style fuzzy matching: lowercase `o` <-> inherent/`ো`/`অ`/`ও`,
///   `sh`/`s` <-> `স`/`শ`/`ষ`, `d` <-> `দ`/`ড`, `dh` <-> `ধ`/`ঢ`,
///   `t` <-> `ত`/`ট`/`ৎ`, `th` <-> `থ`/`ঠ`, `n` <-> `ন`/`ণ`, `j`/`z` <-> `জ`/`য`,
///   `r`/`rr`/`R` <-> `র`/`ড়`/`ঢ়`/`ঋ`/`ৃ`, `ng` <-> `ং`/`ঙ`/`ঙ্গ`, `kSh`/`x` <-> `ক্ষ`/`ক্স`
/// - Uses the official `Suffix` table for inflected Bangla words (`manusher`, `banglar`, `desher`, etc.)
/// - Normalizes Bangla nukta sequences (`য\u09BC` -> `য়`, `ড\u{09BC}` -> `ড়`, `ঢ\u{09BC}` -> `ঢ়`)
/// - Thread-safe with NSLock
final class AvroDictionaryEngine {
    static let shared = AvroDictionaryEngine()

    private struct TableIndex {
        let sortedSkeletons: [String]
        let bySkeleton: [String: [String]]
        let knownSet: Set<String>
    }

    private let lock = NSLock()
    private var db: OpaquePointer?
    private var tableCache: [String: TableIndex] = [:]
    private var suffixMap: [String: [String]] = [:]
    private var maxSuffixLength: Int = 0
    private var wordFrequency: [String: Int] = [:]
    private static let freqKey = "avro_user_word_frequency"
    private let freqDefaults: UserDefaults = {
        if let suite = ProcessInfo.processInfo.environment["AVRO_TEST_DEFAULTS_SUITE"],
           suite.hasPrefix("com.avro.tests."), let defaults = UserDefaults(suiteName: suite) {
            return defaults
        }
        return .standard
    }()

    func recordSelection(_ word: String) {
        let norm = Self.normalizeBangla(word)
        guard !norm.isEmpty, Self.isValidBanglaWord(norm) else { return }
        lock.lock()
        defer { lock.unlock() }
        wordFrequency[norm, default: 0] += 1
        if wordFrequency.count > 500 {
            let trimmed = wordFrequency.sorted { $0.value > $1.value }.prefix(400)
            wordFrequency = Dictionary(uniqueKeysWithValues: trimmed.map { ($0.key, $0.value) })
        }
        freqDefaults.set(wordFrequency, forKey: Self.freqKey)
    }

    static func isValidBanglaWord(_ word: String) -> Bool {
        guard !word.isEmpty else { return false }
        let scalars = Array(word.precomposedStringWithCanonicalMapping.unicodeScalars)
        guard let first = scalars.first, let last = scalars.last else { return false }
        // Must not start with a dependent vowel sign (kar), virama/hasanta, nukta, or combining mark
        if (0x09BE...0x09CD).contains(first.value) || first.value == 0x09BC || first.value == 0x09D7 {
            return false
        }
        // Must not end with a dangling virama/hasanta
        if last.value == 0x09CD {
            return false
        }
        // Reject consecutive dependent vowel signs (double kar) or consecutive viramas
        var prevKar = false
        var prevHasanta = false
        for sc in scalars {
            let isKar = (0x09BE...0x09CC).contains(sc.value) || sc.value == 0x09D7
            let isHasanta = (sc.value == 0x09CD)
            if isKar && prevKar { return false }
            if isHasanta && prevHasanta { return false }
            if isKar && prevHasanta { return false }
            prevKar = isKar
            prevHasanta = isHasanta
        }
        return true
    }

    private static let validTables: Set<String> = [
        "A", "AA", "B", "BH", "C", "CH", "D", "Dd", "Ddh", "Dh",
        "E", "G", "Gh", "H", "I", "II", "J", "JH", "K", "KH",
        "Khandatta", "L", "M", "N", "NGA", "NN", "NYA", "O", "OI", "OU",
        "P", "PH", "R", "RR", "RRH", "RRI", "S", "SH", "SS", "T",
        "TH", "TT", "TTH", "U", "UU", "Y", "Z"
    ]

    private init() {
        if let saved = freqDefaults.dictionary(forKey: Self.freqKey) as? [String: Int] {
            wordFrequency = saved
        }
        openDatabase()
        loadSuffixes()
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    private func openDatabase() {
        guard let url = Bundle.main.url(forResource: "Database", withExtension: "db3") else {
            return
        }
        var handle: OpaquePointer?
        if sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK {
            db = handle
        } else if let handle = handle {
            sqlite3_close(handle)
        }
    }

    private func loadSuffixes() {
        guard let db = db else { return }
        let sql = "SELECT English, Bangla FROM Suffix;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let engPtr = sqlite3_column_text(stmt, 0),
                  let bnPtr = sqlite3_column_text(stmt, 1) else { continue }
            let eng = String(cString: engPtr).lowercased()
            let bn = Self.normalizeBangla(String(cString: bnPtr))
            guard !eng.isEmpty, !bn.isEmpty else { continue }
            if suffixMap[eng] == nil {
                suffixMap[eng] = [bn]
            } else if !suffixMap[eng]!.contains(bn) {
                suffixMap[eng]!.append(bn)
            }
            if eng.count > maxSuffixLength {
                maxSuffixLength = eng.count
            }
        }
    }

    private func loadTableIfNeeded(_ table: String) -> TableIndex? {
        if let cached = tableCache[table] {
            return cached
        }
        guard Self.validTables.contains(table), let db = db else { return nil }
        let sql = "SELECT Words FROM \"\(table)\";"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }

        var bySkeleton: [String: [String]] = [:]
        var knownSet = Set<String>()

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let cStr = sqlite3_column_text(stmt, 0) else { continue }
            let normalized = Self.normalizeBangla(String(cString: cStr))
            if normalized.isEmpty || knownSet.contains(normalized) { continue }
            // Skip stray single vowel signs stored in vowel tables
            if normalized.count == 1, let ch = normalized.first, BanglaChars.kars.contains(ch) {
                continue
            }
            knownSet.insert(normalized)
            let skel = Self.banglaSkeleton(normalized)
            bySkeleton[skel, default: []].append(normalized)
        }

        let idx = TableIndex(sortedSkeletons: bySkeleton.keys.sorted(), bySkeleton: bySkeleton, knownSet: knownSet)
        tableCache[table] = idx
        return idx
    }

    static func normalizeBangla(_ text: String) -> String {
        // NFC decomposes Bengali nukta letters. Fold them back even inside
        // a grapheme with a dependent vowel, where String replacement misses them.
        let scalars = text.precomposedStringWithCanonicalMapping.unicodeScalars
        guard scalars.contains("\u{09BC}") else { return String(scalars) }
        var result = String.UnicodeScalarView()
        for scalar in scalars {
            if scalar.value == 0x09BC, let last = result.last {
                switch last.value {
                case 0x09AF: result.removeLast(); result.append("য়")
                case 0x09A1: result.removeLast(); result.append("ড়")
                case 0x09A2: result.removeLast(); result.append("ঢ়")
                default: result.append(scalar)
                }
            } else {
                result.append(scalar)
            }
        }
        return String(result)
    }

    private func tablesForInput(_ english: String) -> [String] {
        let lower = english.lowercased()
        guard let first = lower.first else { return [] }
        switch first {
        case "a": return ["A", "AA", "E", "O", "OI"]
        case "b": return ["B", "BH"]
        case "c": return ["C", "CH", "K"]
        case "d": return ["D", "Dd", "Dh", "Ddh"]
        case "e": return ["E", "I", "II", "Y", "A", "AA"]
        case "f": return ["PH"]
        case "g": return ["G", "Gh", "J"]
        case "h": return ["H"]
        case "i": return ["I", "II", "E", "OI"]
        case "j": return ["J", "JH", "Z"]
        case "k": return ["K", "KH"]
        case "l": return ["L"]
        case "m": return ["M"]
        case "n": return ["N", "NN", "NGA", "NYA"]
        case "o": return ["A", "O", "OI", "OU", "U", "AA", "E"]
        case "p": return ["P", "PH"]
        case "q": return ["K"]
        case "r": return ["R", "RRI", "RR", "RRH"]
        case "s": return ["S", "SH", "SS"]
        case "t": return ["T", "TT", "TH", "TTH", "Khandatta"]
        case "u": return ["U", "UU", "O"]
        case "v": return ["BH", "B"]
        case "w": return ["O", "B", "U"]
        case "x": return ["E", "K", "Z"]
        case "y": return ["I", "Y", "Z"]
        case "z": return ["Z", "J", "JH"]
        default: return []
        }
    }

    private func cleanWordForLookup(_ input: String) -> String {
        let scalars = input.unicodeScalars.filter { sc in
            let v = sc.value
            return (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A)
        }
        return String(String.UnicodeScalarView(scalars))
    }

    func suggest(for englishInput: String, phoneticResult: String, phoneticPure: String, limit: Int = 8) -> [String] {
        guard limit > 0 else { return [] }
        let normPrimary = Self.normalizeBangla(phoneticResult)
        let normPure = Self.normalizeBangla(phoneticPure)

        // A single key should show the typed letter immediately, without
        // loading entire dictionary tables or guessing a longer word.
        let cleaned = cleanWordForLookup(englishInput)
        // Jo-Nukta is explicit input. Fuzzy matches cannot distinguish it from জ.
        let hasJoNukta = normPure.unicodeScalars.contains("\u{09BC}")
        guard AvroSettings.shared.dictionarySuggestionsEnabled, !normPure.isEmpty, !hasJoNukta,
              (2...32).contains(cleaned.count), cleaned.count == englishInput.count else {
            var basic: [String] = []
            if !normPrimary.isEmpty { basic.append(normPrimary) }
            if !normPure.isEmpty && normPure != normPrimary { basic.append(normPure) }
            return Array(basic.prefix(limit))
        }

        lock.lock()
        defer { lock.unlock() }

        let hasAutoCorrectOverride = (normPrimary != normPure)
        let tables = tablesForInput(cleaned)
        if tables.isEmpty {
            return [normPrimary]
        }

        var loadedTables: [TableIndex] = []
        loadedTables.reserveCapacity(tables.count)
        var exactDictHit: String?
        for t in tables {
            if let idx = loadTableIfNeeded(t) {
                loadedTables.append(idx)
                if exactDictHit == nil && idx.knownSet.contains(normPure) {
                    exactDictHit = normPure
                }
            }
        }

        // Gather candidates via exact phonetic skeleton matches
        let skeletons = Self.englishSkeletons(cleaned)
        var candidateSet = Set<String>()
        var candidates: [String] = []
        candidates.reserveCapacity(48)

        func addCand(_ w: String) {
            if !w.isEmpty && candidateSet.insert(w).inserted {
                candidates.append(w)
            }
        }

        for skel in skeletons {
            for idx in loadedTables {
                if let bucket = idx.bySkeleton[skel] {
                    for w in bucket {
                        addCand(w)
                    }
                }
            }
        }

        // Also match inflected words using the official Suffix table (e.g. manusher, banglar, desher)
        let lowerCleaned = cleaned.lowercased()
        var correctedInflection: String?
        var exactInflection: String?
        let stemParser = AvroPhoneticParser()
        stemParser.autoCorrectEnabled = AvroSettings.shared.autoCorrectEnabled
        if lowerCleaned.count >= 3 && maxSuffixLength > 0 {
            let maxLen = min(maxSuffixLength, lowerCleaned.count - 2)
            for sLen in 1...maxLen {
                let splitIdx = lowerCleaned.index(lowerCleaned.endIndex, offsetBy: -sLen)
                let stem = String(lowerCleaned[..<splitIdx])
                let sufKey = String(lowerCleaned[splitIdx...])
                guard let bnSuffixes = suffixMap[sufKey] else { continue }

                // A verified root plus a known suffix is stronger evidence than
                // a similar-sounding word. Preserve the root's AutoCorrect choice.
                let originalStem = String(cleaned.dropLast(sLen))
                let typedStem = Self.normalizeBangla(stemParser.convertPhoneticOnly(originalStem))
                let preferredStem = Self.normalizeBangla(stemParser.convert(originalStem))
                if loadedTables.contains(where: { $0.knownSet.contains(preferredStem) }) {
                    for suffix in bnSuffixes {
                        guard let word = Self.joinRootAndSuffix(root: preferredStem, suffix: suffix),
                              Self.isValidBanglaWord(word) else { continue }
                        addCand(word)
                        if preferredStem != typedStem && stem.count >= 3 {
                            // A shorter root must not displace শব্দ + ের with সব + দের.
                            // Allow a verified whole word such as বাড়িতে over বারিত + ে.
                            if exactInflection == nil || loadedTables.contains(where: { $0.knownSet.contains(word) }) {
                                correctedInflection = correctedInflection ?? word
                            }
                        } else if word == normPure || sufKey.hasPrefix("gulo") ||
                                    (sufKey == "er" && preferredStem.last == "ই") ||
                                    ["ta", "ti", "tar", "tir"].contains(sufKey) {
                            exactInflection = exactInflection ?? word
                        }
                    }
                }

                let stemSkels = Self.englishSkeletons(stem)
                var stemHits: [String] = []
                for ss in stemSkels {
                    for idx in loadedTables {
                        if let bucket = idx.bySkeleton[ss] {
                            stemHits.append(contentsOf: bucket)
                        }
                    }
                }
                if !stemHits.isEmpty {
                    // Rank the complete bucket once, before truncating. SQLite
                    // row order otherwise excludes roots such as দেশ in desher.
                    let rankedStems = Set(stemHits).map { word in
                        (word, Self.candidateCost(english: stem, pure: typedStem, candidate: word))
                    }.sorted { a, b in
                        if a.1 != b.1 { return a.1 < b.1 }
                        return a.0 < b.0
                    }
                    for (root, _) in rankedStems.prefix(3) {
                        for bnSuf in bnSuffixes.prefix(2) {
                            if let joined = Self.joinRootAndSuffix(root: root, suffix: bnSuf) {
                                addCand(joined)
                            }
                        }
                    }
                }
            }
        }

        // Smart prefix completions while typing (only short, close, real dictionary words — no random alphabetical dump!)
        let lowerEng = cleaned.lowercased()
        let exactSkelSet = Set(skeletons)
        if lowerEng.count >= 2 && candidates.count < limit {
            let targetSkels = skeletons.prefix(2).filter { !$0.isEmpty }
            let maxSkelExtra = lowerEng.count <= 3 ? 3 : 4
            let maxWordLen = normPure.count + 6
            var prefixPool: [(word: String, skelDiff: Int)] = []
            prefixPool.reserveCapacity(64)

            // Binary search the matching range instead of scanning every
            // word in multiple tables on every keystroke.
            search: for idx in loadedTables {
                let keys = idx.sortedSkeletons
                for prefix in targetSkels {
                    var low = 0
                    var high = keys.count
                    while low < high {
                        let mid = (low + high) / 2
                        if keys[mid] < prefix { low = mid + 1 } else { high = mid }
                    }
                    for key in keys[low...] {
                        guard key.hasPrefix(prefix) else { break }
                        let extra = key.count - prefix.count
                        guard (1...maxSkelExtra).contains(extra) else { continue }
                        for word in idx.bySkeleton[key] ?? [] {
                            guard word.count <= maxWordLen, !candidateSet.contains(word),
                                  Self.isValidBanglaWord(word) else { continue }
                            prefixPool.append((word, extra))
                            if prefixPool.count >= 120 { break search }
                        }
                    }
                }
            }

            // Pick only the closest, most natural completions
            let sortedPrefix = prefixPool.sorted { a, b in
                if a.skelDiff != b.skelDiff { return a.skelDiff < b.skelDiff }
                return a.word.count < b.word.count
            }
            for item in sortedPrefix.prefix(24) {
                addCand(item.word)
            }
        }

        // Filter out malformed Unicode sequences and score every verified dictionary candidate
        let strictOnly = AvroSettings.shared.strictDictionaryOnly
        let exactCostCeiling = max(12, lowerEng.count * 3 + 4)
        let prefixCostCeiling = max(14, lowerEng.count * 3 + 6)

        let scored = candidates.compactMap { word -> (word: String, tier: Int, cost: Int, freq: Int)? in
            guard Self.isValidBanglaWord(word) else { return nil }
            let isExact = exactSkelSet.contains(Self.banglaSkeleton(word))
            let tier = isExact ? 0 : 1
            let cost = Self.candidateCost(english: lowerEng, pure: normPure, candidate: word)
            let ceiling = isExact ? exactCostCeiling : prefixCostCeiling
            if strictOnly && cost > ceiling {
                return nil
            }
            let freq = wordFrequency[word] ?? 0
            return (word, tier, cost, freq)
        }.sorted { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            // Boost frequently used user words slightly without overriding huge phonetic mismatches
            let effA = a.cost - min(6, a.freq * 2)
            let effB = b.cost - min(6, b.freq * 2)
            if effA != effB { return effA < effB }
            if a.freq != b.freq { return a.freq > b.freq }
            return a.word.count < b.word.count
        }

        var results: [String] = []
        var seen = Set<String>()
        func emit(_ w: String) {
            if !w.isEmpty && seen.insert(w).inserted {
                results.append(w)
            }
        }

        // Space commits the first candidate. A completion is never an
        // implicit replacement for an exact spelling or an unknown name.
        if hasAutoCorrectOverride { emit(normPrimary) }
        if let hit = correctedInflection ?? exactDictHit ?? exactInflection {
            emit(hit)
            if let exact = exactDictHit { emit(exact) }
        } else if let best = scored.first, best.tier == 0,
                  best.cost <= max(6, lowerEng.count * 2) {
            emit(best.word)
        } else if !hasAutoCorrectOverride {
            emit(normPure)
        }
        if !strictOnly { emit(normPure) }
        for item in scored where results.count < limit {
            emit(item.word)
        }

        if results.count > limit {
            return Array(results.prefix(limit))
        }
        return results
    }

    // MARK: - Smart Bangla Suffix Joiner

    private static func joinRootAndSuffix(root: String, suffix: String) -> String? {
        guard let last = root.unicodeScalars.last, let firstSuf = suffix.unicodeScalars.first else { return nil }
        // Avoid awkward double vowel-sign attachments like বাংলা + ের -> বাংলাের
        if BanglaChars.kars.contains(Character(firstSuf)) {
            if BanglaChars.kars.contains(Character(last)) { return nil }
            if (0x0985...0x0994).contains(last.value) {
                // বই + ের → বইয়ের. A kar cannot attach directly to ই.
                return firstSuf.value == 0x09C7 ? root + "য়" + suffix : nil
            }
        }
        return root + suffix
    }

    // MARK: - Bangla Phonetic Skeleton

    static func banglaSkeleton(_ word: String) -> String {
        var out = ""
        let scalars = Array(word.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let v = scalars[i].value
            // Mark leading vowel so vowel-initial words stay separated from consonant-initial ones
            if i == 0 {
                switch v {
                case 0x0985, 0x0986, 0x0987, 0x0988, 0x0989, 0x098A,
                     0x098F, 0x0990, 0x0993, 0x0994:
                    out.append("^")
                    i += 1
                    continue
                default:
                    break
                }
            }

            // Detect conjunct ক্ষ (ক + ্ + ষ) -> "X" (matches kSh, kkh, kx, x, ksh)
            if i + 2 < scalars.count &&
                scalars[i].value == 0x0995 &&
                scalars[i + 1].value == 0x09CD &&
                scalars[i + 2].value == 0x09B7 {
                out.append("X")
                i += 3
                continue
            }

            // Detect conjunct জ্ঞ (জ + ্ + ঞ) -> "JN" (matches gg, jNG)
            if i + 2 < scalars.count &&
                scalars[i].value == 0x099C &&
                scalars[i + 1].value == 0x09CD &&
                scalars[i + 2].value == 0x099E {
                out.append("Q")
                i += 3
                continue
            }

            // Detect ঙ্গ (ঙ + ্ + গ) -> "G" class / "N" + "G"
            if i + 2 < scalars.count &&
                scalars[i].value == 0x0999 &&
                scalars[i + 1].value == 0x09CD &&
                scalars[i + 2].value == 0x0997 {
                out.append("Ng")
                i += 3
                continue
            }

            switch v {
            case 0x0995: out.append("k")           // ক
            case 0x0996: out.append("K")           // খ
            case 0x0997: out.append("g")           // গ
            case 0x0998: out.append("G")           // ঘ
            case 0x0999, 0x0982: out.append("N")   // ঙ, ং
            case 0x099A, 0x099B: out.append("c")   // চ, ছ
            case 0x099C, 0x09AF: out.append("j")   // জ, য
            case 0x099D: out.append("J")           // ঝ
            case 0x099E, 0x09A3, 0x09A8: out.append("n") // ঞ, ণ, ন
            case 0x099F, 0x09A4, 0x09CE: out.append("t") // ট, ত, ৎ
            case 0x09A0, 0x09A5: out.append("T")   // ঠ, থ
            case 0x09A1, 0x09A6: out.append("d")   // ড, দ
            case 0x09A2, 0x09A7: out.append("D")   // ঢ, ধ
            case 0x09AA: out.append("p")           // প
            case 0x09AB: out.append("f")           // ফ
            case 0x09AC: out.append("b")           // ব
            case 0x09AD: out.append("v")           // ভ
            case 0x09AE: out.append("m")           // ম
            case 0x09B0, 0x09DC, 0x09DD, 0x098B, 0x09C3: out.append("r") // র, ড়, ঢ়, ঋ, ৃ
            case 0x09B2: out.append("l")           // ল
            case 0x09B6, 0x09B7, 0x09B8: out.append("s") // শ, ষ, স
            case 0x09B9, 0x0983: out.append("h")   // হ, ঃ
            case 0x09DF: out.append("y")           // য়
            // Drop vowels/kars/hasanta/chandra/ZWJ/ZWNJ/nukta from consonant skeleton
            default: break
            }
            i += 1
        }
        return out
    }

    // MARK: - English Input -> Candidate Skeletons

    static func englishSkeletons(_ rawEnglish: String) -> [String] {
        let lower = rawEnglish.lowercased()
        let arr = Array(lower)
        var partials: [String] = [""]
        let maxVariants = 12

        func appendChoices(_ choices: [String]) {
            var next: [String] = []
            for p in partials {
                for c in choices {
                    next.append(p + c)
                    if next.count >= maxVariants { break }
                }
                if next.count >= maxVariants { break }
            }
            partials = next
        }

        var i = 0
        let n = arr.count
        while i < n {
            let c = arr[i]
            let rem = n - i

            // Leading vowel marker
            if i == 0 && (c == "a" || c == "e" || c == "i" || c == "o" || c == "u") {
                appendChoices(["^"])
                while i < n && (arr[i] == "a" || arr[i] == "e" || arr[i] == "i" || arr[i] == "o" || arr[i] == "u") {
                    i += 1
                }
                continue
            }

            if rem >= 3 && arr[i] == "k" && arr[i + 1] == "k" && arr[i + 2] == "h" {
                appendChoices(["X"])
                i += 3; continue
            }
            if rem >= 3 && arr[i] == "k" && arr[i + 1] == "s" && arr[i + 2] == "h" {
                appendChoices(["X", "ks"])
                i += 3; continue
            }
            if rem >= 3 && arr[i] == "r" && arr[i + 1] == "r" && arr[i + 2] == "i" {
                appendChoices(i == 0 ? ["^r", "r"] : ["r"])
                i += 3; continue
            }
            if rem >= 2 {
                let pair = String([arr[i], arr[i + 1]])
                switch pair {
                case "kh": appendChoices(["K"]); i += 2; continue
                case "gh": appendChoices(["G"]); i += 2; continue
                case "gg": appendChoices(["Q", "gg"]); i += 2; continue
                case "ng":
                    // `ng` can be ং/ঙ ("N") or ঙ্গ ("Ng") when followed by a vowel (e.g. bangali / rongo)
                    if i + 2 < n && "aeiou".contains(arr[i + 2]) {
                        appendChoices(["N", "Ng"])
                    } else {
                        appendChoices(["N"])
                    }
                    i += 2; continue
                case "ch": appendChoices(["c"]); i += 2; continue
                case "jh": appendChoices(["J"]); i += 2; continue
                case "th": appendChoices(["T"]); i += 2; continue
                case "dh": appendChoices(["D"]); i += 2; continue
                case "ph": appendChoices(["f"]); i += 2; continue
                case "bh": appendChoices(["v"]); i += 2; continue
                case "sh": appendChoices(["s"]); i += 2; continue
                case "rr": appendChoices(["r"]); i += 2; continue
                case "kx": appendChoices(["X"]); i += 2; continue
                case "oo": appendChoices([""]); i += 2; continue
                case "ee": appendChoices([""]); i += 2; continue
                default: break
                }
            }

            switch c {
            case "k", "q": appendChoices(["k"])
            case "g": appendChoices(["g"])
            case "c": appendChoices(["c", "k"])
            case "j": appendChoices(["j"])
            case "z": appendChoices(["j"])
            case "t": appendChoices(["t"])
            case "d": appendChoices(["d"])
            case "n": appendChoices(["n"])
            case "p": appendChoices(["p"])
            case "f": appendChoices(["f"])
            case "b": appendChoices(["b"])
            case "v": appendChoices(["v"])
            case "m": appendChoices(["m"])
            case "r": appendChoices(["r"])
            case "l": appendChoices(["l"])
            case "s": appendChoices(["s"])
            case "h": appendChoices(["h"])
            case "y":
                // `y` can be য় ("y") or ya-phala / য ("j") or vowel-like "" (e.g. priya -> প্রিয়া vs kothay -> কোথায়)
                if i > 0 && !"aeiou".contains(arr[i - 1]) {
                    appendChoices(["j", "y"])
                } else {
                    appendChoices(["y"])
                }
            case "w":
                // `w` can be ওয় ("y"), wa-phala ("b"), or vowel ""
                appendChoices(i == 0 ? ["^y", "^"] : ["b", "y", ""])
            case "x": appendChoices(i == 0 ? ["^ks", "X"] : ["ks", "X"])
            default: break // vowels skipped inside word
            }
            i += 1
        }

        // Deduplicate preserving order
        var seen = Set<String>()
        return partials.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    // MARK: - Fine-Grained Phonetic Ranking

    private static func candidateCost(english: String, pure: String, candidate: String) -> Int {
        // Compute a lightweight penalty comparing the English spelling's vowels & exact consonants
        // against the candidate Bangla word, so e.g. for "tomar" -> "তোমার" beats "তৈমুর"/"তমার",
        // for "kothay" -> "কোথায়" beats "কথায়", for "cholo" -> "চলো" beats "ছল",
        // for "shonar" -> "সোনার" beats "শূন্যর", for "bhasha" -> "ভাষা" beats "ভীষা"!
        var cost = 0
        let candScalars = Array(candidate.unicodeScalars)

        // 1. Reward matching initial consonant/vowel class specifically
        if let engFirst = english.first, let bnFirst = candScalars.first?.value {
            switch (engFirst, bnFirst) {
            case ("c", 0x099A): cost -= 3   // ch -> চ preferred over ছ
            case ("c", 0x099B): cost += 2
            case ("d", 0x09A6) where !english.hasPrefix("dh"): cost -= 1
            case ("d", 0x09A2) where english.hasPrefix("dh"): cost -= 1
            case ("a", 0x0986): cost -= 2   // initial 'a' prefers আ
            case ("a", 0x098F): cost += 1   // 'akhon' -> এখন still wins when consonant skeleton matches
            case ("e", 0x098F): cost -= 3
            case ("o", 0x0985), ("o", 0x0993): cost -= 2
            case ("i", 0x0987): cost -= 2
            case ("u", 0x0989): cost -= 2
            default: break
            }
        }

        // 2. Compare vowel signatures (rough vowel order alignment)
        let engVowels = englishVowelProfile(english)
        let bnVowels = banglaVowelProfile(candidate)
        var vowelDistance = levenshtein(engVowels, bnVowels)
        // Independent vowels inside a word differ from dependent vowel signs.
        let independentVowels: Set<UInt32> = [0x0985, 0x0986, 0x0987, 0x0988, 0x0989, 0x098A, 0x098F, 0x0990, 0x0993, 0x0994]
        cost += candScalars.dropFirst().filter { independentVowels.contains($0.value) }.count * 6
        // A final consonant can carry the inherent vowel typed as 'o'.
        if english.hasSuffix("o"), let last = candidate.unicodeScalars.last,
           (0x0995...0x09B9).contains(last.value) {
            vowelDistance = min(vowelDistance, levenshtein(engVowels, bnVowels + ["o"]))
        }
        cost += vowelDistance * 4

        // 3. Soft tie-break against pure phonetic conversion scalars
        if !pure.isEmpty {
            cost += levenshtein(Array(pure.unicodeScalars), candScalars)
        }

        // 4. Penalize obscure characters (chandra, bisharga, nukta) unless user typed them
        if !english.contains("^") && candidate.contains(BanglaChars.b_Chandra) {
            cost += 5
        }
        if !english.contains(":") && candidate.contains(BanglaChars.b_Bisharga) {
            cost += 5
        }

        // 5. Prefer exact vowel-kar presence when user typed 'a', 'i', 'u', 'e', 'o'
        let finalScalar = candidate.precomposedStringWithCanonicalMapping.unicodeScalars.last?.value
        if english.hasSuffix("o") && (finalScalar == 0x09CB || finalScalar == 0x0993) {
            cost -= 4
        }
        if english.hasSuffix("a") && finalScalar == 0x09BE {
            cost -= 4
        }
        if english.hasSuffix("i") && (finalScalar == 0x09BF || finalScalar == 0x0987) {
            cost -= 3
        }
        if english.hasSuffix("e") && (finalScalar == 0x09C7 || finalScalar == 0x098F) {
            cost -= 3
        }
        if english.hasSuffix("u") && (finalScalar == 0x09C1 || finalScalar == 0x0989) {
            cost -= 3
        }

        return cost
    }

    private static func englishVowelProfile(_ eng: String) -> [Character] {
        var out: [Character] = []
        let arr = Array(eng)
        var i = 0
        while i < arr.count {
            let c = arr[i]
            if i + 1 < arr.count {
                let p = String([c, arr[i + 1]])
                if p == "ee" { out.append("i"); i += 2; continue }
                if p == "oo" { out.append("u"); i += 2; continue }
                if p == "oi" { out.append("O"); i += 2; continue }
                if p == "ou" { out.append("U"); i += 2; continue }
            }
            if c == "a" || c == "e" || c == "i" || c == "u" {
                out.append(c)
            } else if c == "o" {
                out.append("o")
            }
            i += 1
        }
        return out
    }

    private static func banglaVowelProfile(_ word: String) -> [Character] {
        var out: [Character] = []
        for sc in word.precomposedStringWithCanonicalMapping.unicodeScalars {
            switch sc.value {
            case 0x0986, 0x09BE: out.append("a") // আ, া
            case 0x0987, 0x0988, 0x09BF, 0x09C0: out.append("i") // ই, ঈ, ি, ী
            case 0x0989, 0x098A, 0x09C1, 0x09C2: out.append("u") // উ, ঊ, ু, ূ
            case 0x098F, 0x09C7: out.append("e") // এ, ে
            case 0x09C3, 0x09C4: out.append("i") // ঋকার in common roman spellings
            case 0x0985, 0x0993, 0x09CB: out.append("o") // অ, ও, ো
            case 0x0990, 0x09C8: out.append("O") // ঐ, ৈ
            case 0x0994, 0x09CC: out.append("U") // ঔ, ৌ
            default: break
            }
        }
        return out
    }

    private static func levenshtein<T: Equatable>(_ a: [T], _ b: [T]) -> Int {
        let m = a.count
        let n = b.count
        if m == 0 { return n }
        if n == 0 { return m }

        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)

        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = (a[i - 1] == b[j - 1]) ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            swap(&prev, &curr)
        }
        return prev[n]
    }
}
