import Foundation

/// 100% faithful Swift port of Windows Avro Keyboard's clsEnglishToBangla.pas.
/// Preserves every phonetic rule, conjunct, vowel/kar rule, reph, r-fola, y-fola,
/// punctuation handling, case-sensitivity, and AutoCorrect behavior.
final class AvroPhoneticParser {
    private var chars: [Character] = []
    private var ln: Int = 0
    private var pos: Int = 0 // 0-indexed internally
    private var rs: String = ""

    var autoCorrectEnabled: Bool = true
    var enableJoNukta: Bool = false
    private let determineZWNJ_ZWJ: String = BanglaChars.ZWJ

    func convert(_ englishT: String) -> String {
        if englishT.isEmpty { return "" }

        // Exact AutoCorrect match (handles "as is" emoticons AND case-sensitive keys like "OK", "DR.")
        if autoCorrectEnabled {
            if let dictItem = AvroAutoCorrect.shared.lookup(englishT) {
                return dictItem == englishT ? englishT : myConvert(dictItem)
            }
            let (rawStart, rawMid, rawEnd) = cutText(englishT)
            if !rawMid.isEmpty, let dictItem = AvroAutoCorrect.shared.lookup(rawMid) {
                if dictItem == rawMid {
                    return myConvert(correctCase(rawStart)) + rawMid + myConvert(correctCase(rawEnd))
                }
                var tempStr = ""
                if !rawStart.isEmpty { tempStr += myConvert(correctCase(rawStart)) }
                tempStr += myConvert(dictItem)
                if !rawEnd.isEmpty { tempStr += myConvert(correctCase(rawEnd)) }
                return tempStr
            }
        }

        let engStr = correctCase(englishT)

        if autoCorrectEnabled {
            if let dictItem = AvroAutoCorrect.shared.lookup(engStr) {
                return dictItem == engStr ? engStr : myConvert(dictItem)
            } else {
                let (sIgnore, midMain, eIgnore) = cutText(engStr)
                if !midMain.isEmpty, let dictItem = AvroAutoCorrect.shared.lookup(midMain) {
                    var tempStr = ""
                    if !sIgnore.isEmpty { tempStr += myConvert(sIgnore) }
                    tempStr += (dictItem == midMain) ? midMain : myConvert(dictItem)
                    if !eIgnore.isEmpty { tempStr += myConvert(eIgnore) }
                    return tempStr
                } else {
                    return myConvert(engStr)
                }
            }
        } else {
            return myConvert(engStr)
        }
    }

    /// Converts strictly phonetically without AutoCorrect (useful for showing pure phonetic option in preview).
    func convertPhoneticOnly(_ englishT: String) -> String {
        if englishT.isEmpty { return "" }
        return myConvert(correctCase(englishT))
    }

    func correctCase(_ inputT: String) -> String {
        var out = ""
        out.reserveCapacity(inputT.count)
        for ch in inputT {
            switch ch {
            case "o", "O", "i", "I", "u", "U",
                 "d", "D", "g", "G", "j", "n", "N", "r", "R", "s", "S", "t", "T", "y", "Y", "z", "Z":
                out.append(ch)
            case "J":
                out.append(enableJoNukta ? ch : "j")
            default:
                out.append(contentsOf: String(ch).lowercased())
            }
        }
        return out
    }

    private func cutText(_ inputEStr: String) -> (String, String, String) {
        let arr = Array(inputEStr)
        let count = arr.count
        let ignorable: Set<Character> = Set("~ !@#%&*()-_=+[]{}'\";<>/?|\\.".filter { $0 != " " })

        var p = 0
        for i in 0..<count {
            let ch = arr[i]
            if ignorable.contains(ch) {
                p = i + 1
            } else if ch == "," {
                if i + 1 < count && arr[i + 1] == "," { break }
                p = i + 1
            } else if ch == ":" {
                if i + 1 < count && arr[i + 1] == "`" { p = i + 1 } else { break }
            } else if ch == "`" {
                if i >= 1 && (arr[i - 1] == "." || arr[i - 1] == ":") {
                    p = i + 1
                } else {
                    break
                }
            } else {
                break
            }
        }

        let rev = Array(arr.reversed())
        var q = 0
        for i in 0..<(count - p) {
            let ch = rev[i]
            if ignorable.contains(ch) {
                q = i + 1
            } else if ch == "," {
                if i + 1 < rev.count && rev[i + 1] == "," { break }
                q = i + 1
            } else if ch == "`" {
                if i + 1 < rev.count && (rev[i + 1] == ":" || rev[i + 1] == ".") {
                    q = i + 1
                } else {
                    break
                }
            } else if ch == ":" {
                if i >= 1 && rev[i - 1] == "`" {
                    q = i + 1
                } else {
                    break
                }
            } else {
                break
            }
        }

        let sIgnore = String(arr[0..<p])
        let eIgnore = q > 0 ? String(arr[(count - q)..<count]) : ""
        let midMain = String(arr[p..<(count - q)])
        return (sIgnore, midMain, eIgnore)
    }

    // MARK: - Helpers

    private func addRs(_ text: String) {
        rs += text
        pos += 1
    }

    private func addRsEx(_ text: String, _ step: Int) {
        rs += text
        pos += step
    }

    private func cnv(_ compare: String, _ ifTrue: String) -> Bool {
        let compChars = Array(compare)
        let len = compChars.count
        if pos + len > ln { return false }
        for i in 0..<len {
            if chars[pos + i] != compChars[i] { return false }
        }
        rs += ifTrue
        pos += len
        return true
    }

    private func prevT() -> String {
        let i = pos - 1
        if i < 0 || i >= ln { return "" }
        return String(chars[i])
    }

    private func prevTEx(_ offset: Int) -> String {
        let i = pos - offset
        if i < 0 || i >= ln { return "" }
        return String(chars[i])
    }

    private func nextT() -> String {
        let i = pos + 1
        if i < 0 || i >= ln { return "" }
        return String(chars[i])
    }

    private func nextTEx(_ length: Int, skipStart: Int = 0) -> String {
        let len = max(1, length)
        let start = pos + skipStart + 1
        if start < 0 || start >= ln { return "" }
        let end = min(ln, start + len)
        return String(chars[start..<end])
    }

    private func isVowel(_ t: String) -> Bool {
        guard let ch = t.lowercased().first else { return false }
        return ch == "a" || ch == "e" || ch == "i" || ch == "o" || ch == "u"
    }

    private func isConsonant(_ t: String) -> Bool {
        guard let ch = t.lowercased().first else { return false }
        switch ch {
        case "b", "c", "d", "f", "g", "h", "j", "k", "l", "m",
             "n", "p", "q", "r", "s", "t", "v", "w", "x", "y", "z":
            return true
        default:
            return false
        }
    }

    private func isNumber(_ t: String) -> Bool {
        guard let ch = t.first else { return false }
        return ch >= "0" && ch <= "9"
    }

    private func isBeginning() -> Bool {
        let prev = prevT()
        guard let ch = prev.first else { return true }
        if (ch >= "0" && ch <= "9") || (ch >= "A" && ch <= "Z") || (ch >= "a" && ch <= "z") {
            return false
        }
        return true
    }

    // MARK: - Main Converter Loop

    private func myConvert(_ text: String) -> String {
        chars = Array(text)
        ln = chars.count
        pos = 0
        rs = ""

        while pos < ln {
            let tt = chars[pos]
            switch tt {
            // Numbers
            case "0": addRs(BanglaChars.b_0)
            case "1": addRs(BanglaChars.b_1)
            case "2": addRs(BanglaChars.b_2)
            case "3": addRs(BanglaChars.b_3)
            case "4": addRs(BanglaChars.b_4)
            case "5": addRs(BanglaChars.b_5)
            case "6": addRs(BanglaChars.b_6)
            case "7": addRs(BanglaChars.b_7)
            case "8": addRs(BanglaChars.b_8)
            case "9": addRs(BanglaChars.b_9)

            // Vowels
            case "o":
                smallO()

            case "a", "A":
                if nextT() == "Z" {
                    addRsEx(BanglaChars.b_A + BanglaChars.b_Hasanta + BanglaChars.b_Z + BanglaChars.b_AAkar, 2)
                } else if isBeginning() && nextT() != "`" {
                    addRs(BanglaChars.b_AA)
                } else if !isConsonant(prevT()) && prevT() != "a" && nextT() != "`" {
                    addRs(BanglaChars.b_Y + BanglaChars.b_AAkar)
                } else if nextT() == "`" {
                    addRsEx(BanglaChars.b_AAkar, 2)
                } else if prevT() == "a" && nextT() != "`" {
                    addRs(BanglaChars.b_AA)
                } else {
                    addRs(BanglaChars.b_AAkar)
                }

            case "i":
                if (!isConsonant(prevT()) || isBeginning()) && nextT() != "`" {
                    addRs(BanglaChars.b_I)
                } else if nextT() == "`" {
                    addRsEx(BanglaChars.b_Ikar, 2)
                } else {
                    addRs(BanglaChars.b_Ikar)
                }

            case "I":
                if (!isConsonant(prevT()) || isBeginning()) && nextT() != "`" {
                    addRs(BanglaChars.b_II)
                } else if nextT() == "`" {
                    addRsEx(BanglaChars.b_IIkar, 2)
                } else {
                    addRs(BanglaChars.b_IIkar)
                }

            case "u":
                if (!isConsonant(prevT()) || isBeginning()) && nextT() != "`" {
                    addRs(BanglaChars.b_U)
                } else if nextT() == "`" {
                    addRsEx(BanglaChars.b_Ukar, 2)
                } else {
                    addRs(BanglaChars.b_Ukar)
                }

            case "U":
                if (!isConsonant(prevT()) || isBeginning()) && nextT() != "`" {
                    addRs(BanglaChars.b_UU)
                } else if nextT() == "`" {
                    addRsEx(BanglaChars.b_UUkar, 2)
                } else {
                    addRs(BanglaChars.b_UUkar)
                }

            case "e", "E":
                if (!isConsonant(prevT()) || isBeginning()) && nextT() != "`" {
                    if nextT() == "e" {
                        addRsEx(BanglaChars.b_II, 2)
                    } else {
                        addRs(BanglaChars.b_E)
                    }
                } else if nextT() == "`" {
                    addRsEx(BanglaChars.b_Ekar, 2)
                } else {
                    if nextT() == "e" {
                        addRsEx(BanglaChars.b_IIkar, 2)
                    } else {
                        addRs(BanglaChars.b_Ekar)
                    }
                }

            case "O":
                capitalO()

            // Consonants
            case "k": handleK()
            case "G", "g": handleG()
            case "N", "n": handleN()
            case "c": handleC()
            case "J", "j": handleJ()
            case "T", "t": handleT()
            case "D", "d": handleD()
            case "p", "f": handleP()
            case "b", "v": handleB()
            case "m": handleM()
            case "z": addRs(BanglaChars.b_Z)

            case "Z":
                appendYaFolaAfterPrev()

            case "R", "r": handleR()
            case "l": handleL()
            case "S", "s": handleS()
            case "h": handleH()

            case "y":
                if !isConsonant(prevT()) && !isBeginning() {
                    addRs(BanglaChars.b_Y)
                } else if isBeginning() {
                    addRs(BanglaChars.b_I + BanglaChars.b_Y)
                } else {
                    appendYaFolaAfterPrev()
                }

            case "Y":
                addRs(BanglaChars.b_Y)

            case "w":
                if isBeginning() && isVowel(nextT()) {
                    addRs(BanglaChars.b_O + BanglaChars.b_Y)
                } else if isConsonant(prevT()) {
                    addRs(BanglaChars.b_Hasanta + BanglaChars.b_B)
                } else {
                    addRs(BanglaChars.b_O)
                }

            case "q":
                addRs(BanglaChars.b_K)

            case "x":
                if isBeginning() {
                    addRs(BanglaChars.b_E + BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_S)
                } else {
                    addRs(BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_S)
                }

            // Symbols
            case ".":
                handleDot()
            case ":":
                if nextT() != "`" {
                    addRs(BanglaChars.b_Bisharga)
                } else {
                    addRsEx(":", 2)
                }
            case "^":
                if nextT() != "`" {
                    addRs(BanglaChars.b_Chandra)
                } else {
                    addRsEx("^", 2)
                }
            case ",":
                if nextT() == "," {
                    addRsEx(BanglaChars.b_Hasanta + BanglaChars.ZWNJ, 2)
                } else {
                    addRs(",")
                }
            case "$":
                addRs(BanglaChars.b_Taka)
            case "`":
                pos += 1

            default:
                addRs(String(tt))
            }
        }

        return rs
    }

    // MARK: - Letter Handlers (Direct port from clsEnglishToBangla.pas)

    private func appendYaFolaAfterPrev() {
        if prevT() == "r" {
            // When preceding "rr" already emitted reph (র + ্), emit plain য (e.g. কার্য, সূর্য)
            // instead of broken double-hasanta or ZWJ+hasanta.
            if rs.hasSuffix(BanglaChars.b_R + BanglaChars.b_Hasanta) {
                addRs(BanglaChars.b_Z)
                return
            }
            let p2 = prevTEx(2)
            if isConsonant(p2) && p2 != "r" && p2 != "y" && p2 != "w" && p2 != "x" {
                addRs(BanglaChars.b_Hasanta + BanglaChars.b_Z)
            } else {
                addRs(determineZWNJ_ZWJ + BanglaChars.b_Hasanta + BanglaChars.b_Z)
            }
        } else {
            addRs(BanglaChars.b_Hasanta + BanglaChars.b_Z)
        }
    }

    private func handleB() {
        if cnv("bdh", BanglaChars.b_B + BanglaChars.b_Hasanta + BanglaChars.b_Dh) { return }
        if cnv("bhl", BanglaChars.b_Bh + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("bj", BanglaChars.b_B + BanglaChars.b_Hasanta + BanglaChars.b_J) { return }
        if cnv("bd", BanglaChars.b_B + BanglaChars.b_Hasanta + BanglaChars.b_D) { return }
        if cnv("bb", BanglaChars.b_B + BanglaChars.b_Hasanta + BanglaChars.b_B) { return }
        if cnv("bl", BanglaChars.b_B + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("bh", BanglaChars.b_Bh) { return }
        if cnv("vl", BanglaChars.b_Bh + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("b", BanglaChars.b_B) { return }
        if cnv("v", BanglaChars.b_Bh) { return }
    }

    private func handleC() {
        if cnv("cNG", BanglaChars.b_C + BanglaChars.b_Hasanta + BanglaChars.b_NYA) { return }
        if cnv("cch", BanglaChars.b_C + BanglaChars.b_Hasanta + BanglaChars.b_CH) { return }
        if cnv("cc", BanglaChars.b_C + BanglaChars.b_Hasanta + BanglaChars.b_C) { return }
        if cnv("ch", BanglaChars.b_CH) { return }
        if cnv("c", BanglaChars.b_C) { return }
    }

    private func handleD() {
        if cnv("dhn", BanglaChars.b_Dh + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("dhm", BanglaChars.b_Dh + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("dgh", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_GH) { return }
        if cnv("ddh", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_Dh) { return }
        if cnv("dbh", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_Bh) { return }
        if cnv("dv", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_Bh) { return }
        if cnv("dm", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("DD", BanglaChars.b_Dd + BanglaChars.b_Hasanta + BanglaChars.b_Dd) { return }
        if cnv("Dh", BanglaChars.b_Ddh) { return }
        if cnv("dh", BanglaChars.b_Dh) { return }
        if cnv("dg", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_G) { return }
        if cnv("dd", BanglaChars.b_D + BanglaChars.b_Hasanta + BanglaChars.b_D) { return }
        if cnv("D", BanglaChars.b_Dd) { return }
        if cnv("d", BanglaChars.b_D) { return }
    }

    private func handleDot() {
        if cnv("...", "...") { return }
        if cnv(".`", ".") { return }
        if cnv("..", BanglaChars.b_Dari + BanglaChars.b_Dari) { return }
        if isNumber(nextT()) {
            if cnv(".", ".") { return }
        } else if cnv(".", BanglaChars.b_Dari) {
            return
        }
    }

    private func handleG() {
        if cnv("ghn", BanglaChars.b_GH + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("Ghn", BanglaChars.b_GH + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("gdh", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_Dh) { return }
        if cnv("Gdh", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_Dh) { return }
        if cnv("gN", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("GN", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("gn", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("Gn", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("gm", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("Gm", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("gl", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("Gl", BanglaChars.b_G + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("gg", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_NYA) { return }
        if cnv("GG", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_NYA) { return }
        if cnv("Gg", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_NYA) { return }
        if cnv("gG", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_NYA) { return }
        if cnv("gh", BanglaChars.b_GH) { return }
        if cnv("Gh", BanglaChars.b_GH) { return }
        if cnv("g", BanglaChars.b_G) { return }
        if cnv("G", BanglaChars.b_G) { return }
    }

    private func handleH() {
        if cnv("hN", BanglaChars.b_H + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("hn", BanglaChars.b_H + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("hm", BanglaChars.b_H + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("hl", BanglaChars.b_H + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("h", BanglaChars.b_H) { return }
    }

    private func handleJ() {
        if cnv("jjh", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_JH) { return }
        if cnv("jNG", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_NYA) { return }
        if cnv("jh", BanglaChars.b_JH) { return }
        if cnv("jj", BanglaChars.b_J + BanglaChars.b_Hasanta + BanglaChars.b_J) { return }
        if cnv("j", BanglaChars.b_J) { return }
        if enableJoNukta {
            if cnv("J", BanglaChars.b_J + BanglaChars.b_Nukta) { return }
        } else {
            if cnv("J", BanglaChars.b_J) { return }
        }
    }

    private func handleK() {
        if cnv("kkhN", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("kShN", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("kkhm", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("kShm", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("kxN", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("kxm", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("kkh", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("kSh", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("ksh", BanglaChars.b_K + BanglaChars.b_Sh) { return }
        if cnv("kx", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("kk", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_K) { return }
        if cnv("kT", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("kt", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("km", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("kl", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("ks", BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_S) { return }
        if cnv("kh", BanglaChars.b_KH) { return }
        if cnv("k", BanglaChars.b_K) { return }
    }

    private func handleL() {
        if cnv("lbh", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_Bh) { return }
        if cnv("ldh", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_Dh) { return }
        if cnv("lkh", BanglaChars.b_L + BanglaChars.b_KH) { return }
        if cnv("lgh", BanglaChars.b_L + BanglaChars.b_GH) { return }
        if cnv("lph", BanglaChars.b_L + BanglaChars.b_Ph) { return }
        if cnv("lk", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_K) { return }
        if cnv("lg", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_G) { return }
        if cnv("lT", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("lD", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_Dd) { return }
        if cnv("lp", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_P) { return }
        if cnv("lv", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_Bh) { return }
        if cnv("lm", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("ll", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("lb", BanglaChars.b_L + BanglaChars.b_Hasanta + BanglaChars.b_B) { return }
        if cnv("l", BanglaChars.b_L) { return }
    }

    private func handleM() {
        if cnv("mth", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_Th) { return }
        if cnv("mph", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_Ph) { return }
        if cnv("mbh", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_Bh) { return }
        if cnv("mpl", BanglaChars.b_M + BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("mn", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("mp", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_P) { return }
        if cnv("mv", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_Bh) { return }
        if cnv("mm", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("ml", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("mb", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_B) { return }
        if cnv("mf", BanglaChars.b_M + BanglaChars.b_Hasanta + BanglaChars.b_Ph) { return }
        if cnv("m", BanglaChars.b_M) { return }
    }

    private func handleN() {
        if cnv("NgkSh", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("Ngkkh", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("NGch", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_CH) { return }
        if cnv("Nggh", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_GH) { return }
        if cnv("Ngkh", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_KH) { return }
        if cnv("NGjh", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_JH) { return }
        if cnv("ngOU", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_OUkar) { return }
        if cnv("ngOI", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_OIkar) { return }
        if cnv("Ngkx", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("NGc", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_C) { return }
        if cnv("nch", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_CH) { return }
        if cnv("njh", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_JH) { return }
        if cnv("ngh", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_GH) { return }
        if cnv("Ngk", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_K) { return }
        if cnv("Ngx", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_Ss) { return }
        if cnv("Ngg", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G) { return }
        if cnv("Ngm", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("NGj", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_J) { return }
        if cnv("ndh", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_Dh) { return }
        if cnv("nTh", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_Tth) { return }
        if cnv("NTh", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_Tth) { return }
        if cnv("nth", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_Th) { return }
        if cnv("nkh", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_KH) { return }
        if cnv("ngoo", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_Ukar) { return }
        if cnv("ngee", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_IIkar) { return }
        if cnv("ngo", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G) { return }
        if cnv("nga", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_AAkar) { return }
        if cnv("ngi", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_Ikar) { return }
        if cnv("ngI", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_IIkar) { return }
        if cnv("ngu", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_Ukar) { return }
        if cnv("ngU", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_UUkar) { return }
        if cnv("nge", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_Ekar) { return }
        if cnv("ngO", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_G + BanglaChars.b_Okar) { return }
        if cnv("NDh", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_Ddh) { return }
        if cnv("nsh", BanglaChars.b_N + BanglaChars.b_Sh) { return }
        if cnv("Ngr", BanglaChars.b_NGA + BanglaChars.b_R) { return }
        if cnv("NGr", BanglaChars.b_NYA + BanglaChars.b_R) { return }
        if cnv("ngr", BanglaChars.b_Anushar + BanglaChars.b_R) { return }
        if cnv("nj", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_J) { return }
        if cnv("Ng", BanglaChars.b_NGA) { return }
        if cnv("NG", BanglaChars.b_NYA) { return }
        if cnv("nk", BanglaChars.b_NGA + BanglaChars.b_Hasanta + BanglaChars.b_K) { return }
        if cnv("ng", BanglaChars.b_Anushar) { return }
        if cnv("nn", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("NN", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("Nn", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("nm", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("Nm", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("nd", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_D) { return }
        if cnv("nT", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("NT", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("nD", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_Dd) { return }
        if cnv("ND", BanglaChars.b_Nn + BanglaChars.b_Hasanta + BanglaChars.b_Dd) { return }
        if cnv("nt", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("ns", BanglaChars.b_N + BanglaChars.b_Hasanta + BanglaChars.b_S) { return }
        if cnv("nc", BanglaChars.b_NYA + BanglaChars.b_Hasanta + BanglaChars.b_C) { return }
        if cnv("n", BanglaChars.b_N) { return }
        if cnv("N", BanglaChars.b_Nn) { return }
    }

    private func capitalO() {
        if cnv("OI`", BanglaChars.b_OIkar) { return }
        if cnv("OU`", BanglaChars.b_OUkar) { return }
        if cnv("O`", BanglaChars.b_Okar) { return }

        if !isConsonant(prevT()) || isBeginning() {
            if cnv("OI", BanglaChars.b_OI) { return }
            if cnv("OU", BanglaChars.b_OU) { return }
            if cnv("O", BanglaChars.b_O) { return }
        } else {
            if cnv("OI", BanglaChars.b_OIkar) { return }
            if cnv("OU", BanglaChars.b_OUkar) { return }
            if cnv("O", BanglaChars.b_Okar) { return }
        }
    }

    private func smallO() {
        if (!isConsonant(prevT()) || isBeginning()) && nextT() != "`" {
            if cnv("oo", BanglaChars.b_U) { return }
            if cnv("oZ", BanglaChars.b_A + BanglaChars.b_Hasanta + BanglaChars.b_Z) { return }
            if isVowel(prevT()) && prevT() != "o" {
                if cnv("o", BanglaChars.b_O) { return }
            } else if cnv("o", BanglaChars.b_A) {
                return
            }
        }
        if cnv("oo", BanglaChars.b_Ukar) { return }
        if cnv("o`", "") { return }
        if cnv("o", "") { return }
    }

    private func handleP() {
        if cnv("phl", BanglaChars.b_Ph + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("pT", BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("pt", BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("pn", BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("pp", BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_P) { return }
        if cnv("pl", BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("ps", BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_S) { return }
        if cnv("ph", BanglaChars.b_Ph) { return }
        if cnv("fl", BanglaChars.b_Ph + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("f", BanglaChars.b_Ph) { return }
        if cnv("p", BanglaChars.b_P) { return }
    }

    private func handleR() {
        if nextTEx(1, skipStart: 2) == "`" {
            if cnv("rri", BanglaChars.b_RRIkar) { return }
        }
        if !isConsonant(prevT()) || isBeginning() {
            if cnv("rri", BanglaChars.b_RRI) { return }
        } else {
            if cnv("rri", BanglaChars.b_RRIkar) { return }
        }

        let afterRR = nextTEx(1, skipStart: 1)
        if !isConsonant(prevT()) && !isVowel(afterRR) && afterRR != "r" && !afterRR.isEmpty {
            if cnv("rr", BanglaChars.b_R + BanglaChars.b_Hasanta) { return }
        }

        if cnv("Rg", BanglaChars.b_Rr + BanglaChars.b_Hasanta + BanglaChars.b_G) { return }
        if cnv("Rh", BanglaChars.b_Rrh) { return }

        let p = prevT()
        if isConsonant(p) && p != "r" && p != "y" && p != "w" && p != "x" && p != "Z" {
            if cnv("r", BanglaChars.b_Hasanta + BanglaChars.b_R) { return }
        } else {
            if cnv("r", BanglaChars.b_R) { return }
        }

        if cnv("R", BanglaChars.b_Rr) { return }
    }

    private func handleS() {
        if cnv("shch", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_CH) { return }
        if cnv("ShTh", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Tth) { return }
        if cnv("Shph", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Ph) { return }
        if cnv("Sch", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_CH) { return }
        if cnv("skl", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_K + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("skh", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_KH) { return }
        if cnv("sth", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_Th) { return }
        if cnv("sph", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_Ph) { return }
        if cnv("shc", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_C) { return }
        if cnv("sht", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("shn", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("shm", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("shl", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("Shk", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_K) { return }
        if cnv("ShT", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("ShN", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Nn) { return }
        if cnv("Shp", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_P) { return }
        if cnv("Shf", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_Ph) { return }
        if cnv("Shm", BanglaChars.b_Ss + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("spl", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_P + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("sk", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_K) { return }
        if cnv("Sc", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_C) { return }
        if cnv("sT", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("st", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("sn", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("sp", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_P) { return }
        if cnv("sf", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_Ph) { return }
        if cnv("sm", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("sl", BanglaChars.b_S + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("sh", BanglaChars.b_Sh) { return }
        if cnv("St", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("Sn", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("Sm", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("Sl", BanglaChars.b_Sh + BanglaChars.b_Hasanta + BanglaChars.b_L) { return }
        if cnv("Sh", BanglaChars.b_Ss) { return }
        if cnv("s", BanglaChars.b_S) { return }
        if cnv("S", BanglaChars.b_Sh) { return }
    }

    private func handleT() {
        if cnv("tth", BanglaChars.b_T + BanglaChars.b_Hasanta + BanglaChars.b_Th) { return }
        if cnv("t``", BanglaChars.b_Khandatta) { return }
        if cnv("TT", BanglaChars.b_Tt + BanglaChars.b_Hasanta + BanglaChars.b_Tt) { return }
        if cnv("Tm", BanglaChars.b_Tt + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("Th", BanglaChars.b_Tth) { return }
        if cnv("tn", BanglaChars.b_T + BanglaChars.b_Hasanta + BanglaChars.b_N) { return }
        if cnv("tm", BanglaChars.b_T + BanglaChars.b_Hasanta + BanglaChars.b_M) { return }
        if cnv("th", BanglaChars.b_Th) { return }
        if cnv("tt", BanglaChars.b_T + BanglaChars.b_Hasanta + BanglaChars.b_T) { return }
        if cnv("T", BanglaChars.b_Tt) { return }
        if cnv("t", BanglaChars.b_T) { return }
    }
}
