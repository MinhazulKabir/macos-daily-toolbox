import Foundation
#if canImport(InputMethodKit)
import Cocoa
import InputMethodKit
#endif

// MARK: - Minimal Test Framework

var passed = 0
var failed = 0
var failures: [String] = []

func check(_ cond: Bool, _ label: String, _ detail: String = "") {
    if cond {
        passed += 1
    } else {
        failed += 1
        let msg = detail.isEmpty ? label : "\(label) — \(detail)"
        failures.append(msg)
    }
}

func checkEq(_ actual: String, _ expected: String, _ label: String) {
    if actual == expected {
        passed += 1
    } else {
        failed += 1
        let aHex = actual.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: " ")
        let eHex = expected.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: " ")
        failures.append("\(label): got \"\(actual)\" [\(aHex)], expected \"\(expected)\" [\(eHex)]")
    }
}

#if canImport(InputMethodKit)
// MARK: - Mock IMKTextInput

final class MockTextClient: NSObject, IMKTextInput {
    var inserted: [String] = []
    var marked: String = ""
    var markedSelection: NSRange = NSRange(location: 0, length: 0)
    var lineRect: NSRect = NSRect(x: 200, y: 400, width: 2, height: 18)

    func reset() {
        inserted.removeAll()
        marked = ""
        markedSelection = NSRange(location: 0, length: 0)
    }

    func fullText() -> String { inserted.joined() }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let s = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        inserted.append(s)
        marked = ""
        markedSelection = NSRange(location: 0, length: 0)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        let s = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        marked = s
        markedSelection = selectionRange
    }

    func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    func markedRange() -> NSRange {
        marked.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: marked.utf16.count)
    }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! { NSAttributedString(string: "") }
    func length() -> Int { 0 }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode, inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { 0 }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineHeightRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        if let ptr = lineHeightRect {
            ptr.pointee = lineRect
        }
        return [:]
    }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { "com.test.MockApp" }
    func windowLevel() -> CGWindowLevel { 0 }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "mock-client-1" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { "" }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { lineRect }
}

func makeKeyEvent(chars: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: modifiers,
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        characters: chars,
        charactersIgnoringModifiers: chars.lowercased(),
        isARepeat: false,
        keyCode: keyCode
    )!
}

#endif

// MARK: - Test 1: Resources Loaded

@main
enum AvroTestRunner {
static func main() {
setbuf(stdout, nil)
print("=== AvroMac test suite ===")
check(AvroAutoCorrect.shared.entries.count >= 2400, "autodict loaded", "count=\(AvroAutoCorrect.shared.entries.count)")

// MARK: - Test 2: Phonetic Parser Core Rules

let parser = AvroPhoneticParser()
parser.autoCorrectEnabled = false
parser.enableJoNukta = false

let phoneticCases: [(String, String)] = [
    ("bangla", "বাংলা"),
    ("bangladesh", "বাংলাদেশ"),
    ("ami", "আমি"),
    ("tumi", "তুমি"),
    ("amader", "আমাদের"),
    ("desh", "দেশ"),
    ("bhasha", "ভাশা"),
    ("bhaSha", "ভাষা"),
    ("vasha", "ভাশা"),
    ("vaSha", "ভাষা"),
    ("bhalo", "ভাল"),
    ("bhalO", "ভালো"),
    ("kemon", "কেমন"),
    ("achO", "আছো"),
    ("dhaka", "ধাকা"),
    ("Dhaka", "ঢাকা"),
    ("shonar", "শনার"),
    ("sOnar", "সোনার"),
    ("kOthay", "কোথায়"),
    ("kothay", "কথায়"),
    ("kotha", "কথা"),
    ("rri", "ঋ"),
    ("rriju", "ঋজু"),
    ("krriShi", "কৃষি"),
    ("korrmo", "কর্ম"),
    ("orrko", "অর্ক"),
    ("sUrrz", "সূর্য"),
    ("karrz", "কার্য"),
    ("karryo", "কার্য"),
    ("sUrryo", "সূর্য"),
    ("dhOIrryo", "ধৈর্য"),
    ("aZpl", "অ্যাপ্ল"),
    ("aZpol", "অ্যাপল"),
    ("aZkaunT", "অ্যাকাউন্ট"),
    ("baZ", "বঅ্যা"),
    ("byakoroN", "ব্যাকরণ"),
    ("hyalO", "হ্যালো"),
    ("ca^d", "চাঁদ"),
    ("ha^s", "হাঁস"),
    ("t``", "ৎ"),
    ("hot``", "হৎ"),
    ("bangla.", "বাংলা।"),
    ("2026", "২০২৬"),
    ("12.34", "১২.৩৪"),
    ("...", "..."),
    ("..", "।।"),
    (".`", "."),
    (":`", ":"),
    ("^`", "^"),
    ("du:kh", "দুঃখ"),
    ("$100", "৳১০০"),
    ("kSh", "ক্ষ"),
    ("kkh", "ক্ষ"),
    ("ksh", "কশ"),
    ("gg", "জ্ঞ"),
    ("jNG", "জ্ঞ"),
    ("NgkSh", "ঙ্ক্ষ"),
    ("Ngkkh", "ঙ্ক্ষ"),
    ("Ngkx", "ঙ্ক্ষ"),
    ("Ngx", "ঙ্ক্ষ"),
    ("onakaNgkhita", "অনাকাঙ্খিতা"),
    ("onakaNgkhito", "অনাকাঙ্খিত"),
    ("onakaNgkxita", "অনাকাঙ্ক্ষিতা"),
    ("onakaNgkxito", "অনাকাঙ্ক্ষিত"),
    ("onakaNgxita", "অনাকাঙ্ক্ষিতা"),
    ("onakaNgxito", "অনাকাঙ্ক্ষিত"),
    ("rZab", "র\u{200D}\u{09CD}\u{09AF}াব"),
    ("ryab", "র\u{200D}\u{09CD}\u{09AF}াব"),
    ("kryak", "ক্র\u{09CD}\u{09AF}াক"),
    ("ngo", "ঙ্গ"),
    ("bengol", "বেঙ্গল"),
    ("rong", "রং"),
    ("shongbad", "শংবাদ"),
    ("OI", "ঐ"),
    ("OU", "ঔ"),
    ("kOI", "কৈ"),
    ("kOU", "কৌ"),
    ("oi", "অই"),
    ("ee", "ঈ"),
    ("kee", "কী"),
    ("oo", "উ"),
    ("koo", "কু"),
    ("i`", "ি"),
    ("a`", "া"),
    ("u`", "ু"),
    ("e`", "ে"),
    ("O`", "ো"),
    ("OI`", "ৈ"),
    ("OU`", "ৌ"),
    ("k,,k", "ক\u{09CD}\u{200C}ক"),
    ("x", "এক্স"),
    ("ox", "অক্স"),
    ("q", "ক"),
    ("wa", "ওয়া"),
    ("kwa", "ক্বা"),
    ("gOru", "গোরু"),
    ("dOka", "দোকা"),
    ("kShN", "ক্ষ্ণ"),
    ("kShm", "ক্ষ্ম"),
    ("ngOU", "ঙ্গৌ"),
    ("ngOI", "ঙ্গৈ"),
    ("ngu", "ঙ্গু"),
    ("nga", "ঙ্গা"),
    ("ngi", "ঙ্গি"),
    ("ngoo", "ঙ্গু"),
    ("ngee", "ঙ্গী"),
    ("ngoi", "ঙ্গই"),
    ("rri`", "ৃ"),
    ("krri`", "কৃ"),
    ("rri", "ঋ"),
    ("prri`", "পৃ"),
    ("d,m", "দ,ম"),
    ("d,,m", "দ\u{09CD}\u{200C}ম"),
    ("tth", "ত্থ"),
    ("cNG", "চ্ঞ"),
    ("cch", "চ্ছ"),
    ("nch", "ঞ্ছ"),
    ("njh", "ঞ্ঝ"),
    ("nc", "ঞ্চ"),
    ("nj", "ঞ্জ"),
    ("shch", "শ্ছ"),
    ("ShTh", "ষ্ঠ"),
    ("skl", "স্ক্ল"),
    ("spl", "স্প্ল"),
    ("jO", "জো"),
]

for (inp, exp) in phoneticCases {
    let out = parser.convert(inp)
    checkEq(out, exp, "phonetic(\"\(inp)\")")
}

// Jo-Nukta test
parser.enableJoNukta = true
checkEq(parser.convert("J"), "জ\u{09BC}", "JoNukta enabled J")
checkEq(parser.convert("kJ"), "কজ\u{09BC}", "JoNukta enabled kJ")
parser.enableJoNukta = false
checkEq(parser.convert("J"), "জ", "JoNukta disabled J")

// MARK: - Test 3: AutoCorrect All Entries Audit

parser.autoCorrectEnabled = true
var acIssues: [String] = []
let acSamples: [(String, String)] = [
    ("OK", "ওকে"),
    ("(OK)", "(ওকে)"),
    ("(xD)", "(xD)"),
    ("ok", "ওকে"),
    ("Ok", "ওকে"),
    (":)", ":)"),
    (":-D", ":-D"),
    ("xD", "xD"),
    ("dr.", "ডঃ"),
    ("Dr.", "ডঃ"),
    ("DR.", "ডঃ"),
    ("e-mail", "ই-মেল"),
    ("youtube", "ইউটিউব"),
    ("1st", "১ম"),
    ("2nd", "২য়"),
    ("3rd", "৩য়"),
    ("4th", "৪র্থ"),
    ("6th", "৬ষ্ঠ"),
    ("m.b.b.s", "এম.বি.বি.এস"),
    ("brb", "একটু পরে আসছি"),
    ("hello", parser.convert("hello")),
    ("bangla.", "বাংলা।"),
    ("(bangla)", "(বাংলা)"),
]
for (inp, exp) in acSamples {
    let got = parser.convert(inp)
    checkEq(got, exp, "autocorrect(\"\(inp)\")")
}

// Audit every single autodict entry!
var acCrashOrEmpty = 0
var acMismatchKeyCase = 0
for (k, v) in AvroAutoCorrect.shared.entries {
    let got = parser.convert(k)
    if got.isEmpty && !v.isEmpty {
        acCrashOrEmpty += 1
        acIssues.append("EMPTY: \(k) -> \(v)")
    }
    if v == k && got != k {
        acMismatchKeyCase += 1
        acIssues.append("ASIS-BROKEN: \(k) -> got \(got)")
    }
    if v != k {
        // Also check parser converts k to myConvert(v)
        let pureRef = AvroPhoneticParser()
        pureRef.autoCorrectEnabled = false
        let expectedFromV = pureRef.convert(v)
        if got != expectedFromV && !expectedFromV.isEmpty {
            acMismatchKeyCase += 1
            if acIssues.count < 30 {
                acIssues.append("AC-MISS: key=\"\(k)\" target=\"\(v)\" got=\"\(got)\" expected=\"\(expectedFromV)\"")
            }
        }
    }
}
check(acCrashOrEmpty == 0, "autodict no empty outputs", "count=\(acCrashOrEmpty)")
check(acMismatchKeyCase == 0, "autodict all keys resolve correctly", "mismatches=\(acMismatchKeyCase), samples=\(acIssues.prefix(8))")

// MARK: - Test 3b: Fuzz Test (10,000 random inputs)

let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.:^`,$-()!/?'\" ")
var seed: UInt64 = 0xDEADBEEF12345678
func nextRand() -> Int {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Int((seed >> 33) & 0x7FFFFFFF)
}
let fuzzStart = Date()
var fuzzBad = 0
var fuzzSamples: [String] = []
for i in 0..<10_000 {
    let len = (nextRand() % 24)
    var s = ""
    s.reserveCapacity(len)
    for _ in 0..<len {
        s.append(alphabet[nextRand() % alphabet.count])
    }
    parser.autoCorrectEnabled = (i % 2 == 0)
    parser.enableJoNukta = (i % 3 == 0)
    let out = parser.convert(s)
    // Check for double-hasanta (্্) or broken outputs
    if out.contains("\u{09CD}\u{09CD}") {
        fuzzBad += 1
        if fuzzSamples.count < 8 {
            fuzzSamples.append("DOUBLE_HASANTA: \"\(s)\" -> \"\(out)\"")
        }
    }
    // Check no stray ` escape survives
    if out.contains("`") && !s.contains(":`") && !s.contains("^`") {
        // Only valid if matched an as-is entry
        if AvroAutoCorrect.shared.lookup(s) != s {
            fuzzBad += 1
            if fuzzSamples.count < 8 {
                fuzzSamples.append("STRAY_BACKTICK: \"\(s)\" -> \"\(out)\"")
            }
        }
    }
}
let fuzzMs = Date().timeIntervalSince(fuzzStart) * 1000.0
print(String(format: "Fuzz test: 10,000 inputs in %.1f ms (bad=%d)", fuzzMs, fuzzBad))
check(fuzzBad == 0, "fuzz 10k zero double-hasanta/stray-backtick", "bad=\(fuzzBad) samples=\(fuzzSamples)")
parser.autoCorrectEnabled = true
parser.enableJoNukta = false

// MARK: - Test 4: Fixed Layouts Audit (all 5 layouts)

let fixedEngine = AvroFixedLayoutEngine.shared
let testKeys: [(UInt16, String)] = [
    (0x00, "Key_A"), (0x0B, "Key_B"), (0x08, "Key_C"), (0x02, "Key_D"),
    (0x0E, "Key_E"), (0x03, "Key_F"), (0x05, "Key_G"), (0x04, "Key_H"),
    (0x22, "Key_I"), (0x26, "Key_J"), (0x28, "Key_K"), (0x25, "Key_L"),
    (0x2E, "Key_M"), (0x2D, "Key_N"), (0x1F, "Key_O"), (0x23, "Key_P"),
    (0x0C, "Key_Q"), (0x0F, "Key_R"), (0x01, "Key_S"), (0x11, "Key_T"),
    (0x20, "Key_U"), (0x09, "Key_V"), (0x0D, "Key_W"), (0x07, "Key_X"),
    (0x10, "Key_Y"), (0x06, "Key_Z"),
    (0x1D, "Key_0"), (0x12, "Key_1"), (0x13, "Key_2"), (0x14, "Key_3"),
    (0x15, "Key_4"), (0x17, "Key_5"), (0x16, "Key_6"), (0x1A, "Key_7"),
    (0x1C, "Key_8"), (0x19, "Key_9"),
    (0x32, "Key_OEM3"), (0x1B, "Key_MINUS"), (0x18, "Key_PLUS"),
    (0x21, "Key_OEM4"), (0x1E, "Key_OEM6"), (0x2A, "Key_OEM5"),
    (0x29, "Key_OEM1"), (0x27, "Key_OEM7"), (0x2B, "Key_COMMA"),
    (0x2F, "Key_PERIOD"), (0x2C, "Key_OEM2"),
]

let modSets = [
    ("Normal", false, false),
    ("Shift", true, false),
    ("AltGr", false, true),
    ("ShiftAltGr", true, true),
]

var entityBugs: [String] = []
var puaBugs: [String] = []
for mode in AvroKeyboardMode.allCases where mode.isFixedLayout {
    var mappedCount = 0
    for (kc, stem) in testKeys {
        for (modName, shift, option) in modSets {
            if let out = fixedEngine.translate(keyCode: kc, shift: shift, option: option, mode: mode) {
                mappedCount += 1
                if out.contains("&apos;") || out.contains("&quot;") || out.contains("&lt;") || out.contains("&gt;") || out.contains("&amp;") {
                    entityBugs.append("\(mode.rawValue) \(stem)_\(modName)=\(out)")
                }
                for sc in out.unicodeScalars {
                    if (0xE000...0xF8FF).contains(sc.value) {
                        puaBugs.append("\(mode.rawValue) \(stem)_\(modName)=U+\(String(format: "%04X", sc.value))")
                    }
                }
            }
        }
    }
    let numberPad: [UInt16] = [0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5B, 0x5C]
    let digits = numberPad.compactMap { fixedEngine.translate(keyCode: $0, shift: false, option: false, mode: mode) }
    checkEq(digits.joined(), "০১২৩৪৫৬৭৮৯", "Number pad \(mode.rawValue)")
    check(mappedCount >= 80, "layout loaded \(mode.rawValue)", "mapped=\(mappedCount)")
}
check(entityBugs.isEmpty, "fixed layouts no XML entities", "count=\(entityBugs.count), samples=\(entityBugs.prefix(5))")
check(puaBugs.isEmpty, "fixed layouts no PUA glyphs", "count=\(puaBugs.count), samples=\(puaBugs.prefix(5))")

// MARK: - Test 5: Dictionary Engine Recall & Latency

AvroSettings.shared.dictionarySuggestionsEnabled = true
let dictTests: [(String, String)] = [
    ("bangla", "বাংলা"),
    ("bangladesh", "বাংলাদেশ"),
    ("amader", "আমাদের"),
    ("amar", "আমার"),
    ("tomar", "তোমার"),
    ("manush", "মানুষ"),
    ("manusher", "মানুষের"),
    ("desher", "দেশের"),
    ("kothay", "কোথায়"),
    ("shonar", "সোনার"),
    ("valobasha", "ভালোবাসা"),
    ("dhaka", "ঢাকা"),
    ("kolkata", "কলকাতা"),
    ("cholo", "চলো"),
    ("prothom", "প্রথম"),
    ("shomoy", "সময়"),
    ("jibon", "জীবন"),
    ("bhasha", "ভাষা"),
    ("akhon", "এখন"),
    ("porikkha", "পরীক্ষা"),
    ("shiksha", "শিক্ষা"),
    ("banglar", "বাংলার"),
    ("prithibi", "পৃথিবী"),
    ("shurjo", "সূর্য"),
    ("chandra", "চন্দ্র"),
    ("bristi", "বৃষ্টি"),
    ("bhalobasha", "ভালোবাসা"),
    ("desh", "দেশ"),
    ("korbo", "করব"),
    ("ami", "আমি"),
    ("sundor", "সুন্দর"),
    ("ekhon", "এখন"),
    ("kotha", "কথা"),
    ("shob", "সব"),
    ("bhalo", "ভালো"),
    ("dhonnobad", "ধন্যবাদ"),
    ("jabo", "যাবো"),
    ("bari", "বাড়ি"),
    ("hoye", "হয়ে"),
    ("hoy", "হয়"),
    ("sob", "সব"),
    ("thik", "ঠিক"),
    ("jei", "যেই"),
    ("tomake", "তোমাকে"),
    ("bhalobashi", "ভালোবাসি"),
    ("acho", "আছো"),
    ("eta", "এটা"),
    ("she", "সে"),
    ("barite", "বাড়িতে"),
    ("barir", "বাড়ির"),
    ("barigulo", "বাড়িগুলো"),
    ("bristite", "বৃষ্টিতে"),
    ("brishtir", "বৃষ্টির"),
    ("shomoyer", "সময়ের"),
    ("shomoyta", "সময়টা"),
    ("shobder", "শব্দের"),
    ("bhaloi", "ভালোই"),
    ("bhashay", "ভাষায়"),
    ("boiti", "বইটি"),
    ("boier", "বইয়ের"),
    ("boigulo", "বইগুলো"),
    ("somossar", "সমস্যার"),
    ("naam", "নাম"),
    ("raat", "রাত"),
    ("gaan", "গান"),
    ("shobai", "সবাই"),
    ("jai", "যাই"),
    ("jachhi", "যাচ্ছি"),
    ("achhi", "আছি"),
    ("achho", "আছো"),
    ("chhilo", "ছিল"),
    ("ekta", "একটা"),
    ("kono", "কোনো"),
    ("boro", "বড়ো"),
    ("ekhono", "এখনো"),
]

let t0 = Date()
var dictHits = 0
var dictMisses: [String] = []
for (eng, expectedWord) in dictTests {
    parser.autoCorrectEnabled = true
    let prim = parser.convert(eng)
    let pure = parser.convertPhoneticOnly(eng)
    let sugg = AvroDictionaryEngine.shared.suggest(for: eng, phoneticResult: prim, phoneticPure: pure, limit: 8)
    let normSugg = sugg.map { $0.replacingOccurrences(of: "\u{09AF}\u{09BC}", with: "\u{09DF}") }
    let normExp = expectedWord.replacingOccurrences(of: "\u{09AF}\u{09BC}", with: "\u{09DF}")
    checkEq(sugg.first ?? "", expectedWord, "First suggestion for \(eng)")
    if normSugg.contains(normExp) {
        dictHits += 1
    } else {
        dictMisses.append("\"\(eng)\" (expected \"\(expectedWord)\", got \(sugg.prefix(5)))")
    }
}
let dictElapsedMs = Date().timeIntervalSince(t0) * 1000.0
// Measure warm cache latency too
let tw0 = Date()
for (eng, _) in dictTests {
    parser.autoCorrectEnabled = true
    let prim = parser.convert(eng)
    let pure = parser.convertPhoneticOnly(eng)
    _ = AvroDictionaryEngine.shared.suggest(for: eng, phoneticResult: prim, phoneticPure: pure, limit: 8)
}
let warmMs = Date().timeIntervalSince(tw0) * 1000.0
check(dictHits == dictTests.count, "dictionary recall", "hits=\(dictHits)/\(dictTests.count) misses=\(dictMisses)")
print(String(format: "Dict cold: %d/%d hits in %.1f ms (avg %.2f ms) | warm: %.1f ms (avg %.2f ms)", dictHits, dictTests.count, dictElapsedMs, dictElapsedMs / Double(dictTests.count), warmMs, warmMs / Double(dictTests.count)))
if !dictMisses.isEmpty {
    print("Dict misses: \(dictMisses)")
}

// Verify the committed default separately from dictionary recall.
let engine = AvroDictionaryEngine.shared
parser.enableJoNukta = true
for input in ["Ja", "Jomi"] {
    let raw = parser.convertPhoneticOnly(input)
    checkEq(engine.suggest(for: input, phoneticResult: parser.convert(input),
                           phoneticPure: raw).first ?? "", raw, "Jo-Nukta for \(input)")
}
parser.enableJoNukta = false
AvroSettings.shared.autoCorrectEnabled = false
checkEq(engine.suggest(for: "barite", phoneticResult: "বারিতে", phoneticPure: "বারিতে").first ?? "",
        "বারিতে", "Suffix respects disabled AutoCorrect")
AvroSettings.shared.autoCorrectEnabled = true
for input in ["k", "o", "T", "minhaz"] {
    let raw = parser.convertPhoneticOnly(input)
    let choices = engine.suggest(for: input, phoneticResult: raw, phoneticPure: raw)
    checkEq(choices.first ?? "", raw, "Preserve phonetic spelling for \(input)")
}
checkEq(AvroDictionaryEngine.banglaSkeleton("রঙ্গ"), "rNg", "Conjunct nga skeleton")
checkEq(AvroDictionaryEngine.banglaSkeleton(AvroDictionaryEngine.normalizeBangla("বাড\u{09BC}ি")),
        "br", "Decomposed nukta before i-kar")
parser.autoCorrectEnabled = false
checkEq(parser.convert("bari"), "বারি", "AutoCorrect disabled")
parser.autoCorrectEnabled = true
AvroSettings.shared.dictionarySuggestionsEnabled = false
check(engine.suggest(for: "bari", phoneticResult: parser.convert("bari"),
                     phoneticPure: parser.convertPhoneticOnly("bari"), limit: 1) == ["বাড়ি"],
      "AutoCorrect works without dictionary and respects limit")
AvroSettings.shared.dictionarySuggestionsEnabled = true
AvroSettings.shared.strictDictionaryOnly = false
check(engine.suggest(for: "bari", phoneticResult: parser.convert("bari"),
                     phoneticPure: parser.convertPhoneticOnly("bari")).contains("বারি"),
      "Raw spelling remains selectable")
AvroSettings.shared.strictDictionaryOnly = true

// Exercise the same composition state that handles keystrokes on macOS.
let composition = AvroComposition()
func typeWord(_ input: String) -> String {
    var committed = ""
    composition.reset()
    for key in input {
        if composition.shouldCommit(before: key) {
            committed += composition.selectedText
            composition.reset()
        }
        if composition.accepts(key) {
            composition.append(key)
        } else {
            committed += composition.selectedText + String(key)
            composition.reset()
        }
    }
    return committed + composition.selectedText
}

for (input, expected) in [
    ("porikkha,ami", "পরীক্ষা,আমি"), ("prithibi...", "পৃথিবী..."),
    ("porikkha.`", "পরীক্ষা."), ("porikkha.ami", "পরীক্ষা।আমি"),
    ("bristite,", "বৃষ্টিতে,"), ("bari!", "বাড়ি!"), ("dr.", "ডঃ"),
    ("12.34", "১২.৩৪"), ("m.b.b.s", "এম.বি.বি.এস"), ("d,,m", "দ\u{09CD}\u{200C}ম"),
    (":-D", ":-D"), ("e-mail", "ই-মেল"), ("check-post", "চেকপোস্ট"),
    ("semi-final", "সেমি-ফাইনাল"), ("OK", "ওকে")
] {
    checkEq(typeWord(input), expected, "Composition \(input)")
}
let original = typeWord("bari")
composition.moveSelection(backward: false)
let alternate = composition.selectedText
check(alternate != original, "Cycle to a different spelling")
composition.append(".")
checkEq(composition.selectedText, alternate + "।", "Keep selection with punctuation")
composition.backspace()
checkEq(composition.selectedText, alternate, "Restore spelling on backspace")
composition.moveSelection(backward: true)
checkEq(composition.selectedText, original, "Cycle backwards")
composition.reset()
checkEq(composition.selectedText, "", "Reset clears selection")

// Settings clamp test
let savedFont = AvroSettings.shared.previewFontSize
AvroSettings.shared.previewFontSize = 999
check(AvroSettings.shared.previewFontSize == AvroSettings.maxFontSize, "Settings clamps max font size")
AvroSettings.shared.previewFontSize = 2
check(AvroSettings.shared.previewFontSize == AvroSettings.minFontSize, "Settings clamps min font size")
AvroSettings.shared.previewFontSize = savedFont

#if canImport(InputMethodKit)
// MARK: - Test 6: IMKInputController End-to-End Simulation

print("Testing AppKit")
_ = NSApplication.shared
print("Testing InputMethodKit server")
if let bundleID = Bundle.main.bundleIdentifier,
   let serverName = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
   let server = IMKServer(name: serverName, bundleIdentifier: bundleID) {
    let client = MockTextClient()
    print("Testing input controller")
    // Only InputMethodKit can supply a client proxy at initialization.
    // Send the mock directly with each event instead.
    let ctrl = AvroInputController(server: server, delegate: nil, client: nil)!
    AvroSettings.shared.mode = .phonetic
    AvroSettings.shared.autoCorrectEnabled = true
    AvroSettings.shared.previewWindowEnabled = false

    // Type "bangla" + Space
    client.reset()
    print("Testing client activation")
    ctrl.activateServer(client)
    print("Testing marked text")
    for ch in "bangla" {
        let handled = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client)
        check(handled, "IMK handles '\(ch)'")
    }
    checkEq(client.marked, "বাংলা", "IMK marked text for 'bangla'")
    let spaceHandled = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: client)
    check(spaceHandled, "IMK handles Space")
    checkEq(client.fullText(), "বাংলা ", "IMK commit 'bangla '")

    // Left Arrow while composing must NOT append \u{F702}!
    client.reset()
    for ch in "ami" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    let leftHandled = ctrl.handle(makeKeyEvent(chars: "\u{F702}", keyCode: 123), client: client)
    check(!client.fullText().contains("\u{F702}"), "IMK LeftArrow no PUA leak", "text=\(client.fullText().unicodeScalars.map { String(format: "%04X", $0.value) }) handled=\(leftHandled)")

    // Right Arrow while composing must NOT append \u{F703}!
    client.reset()
    for ch in "ami" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    _ = ctrl.handle(makeKeyEvent(chars: "\u{F703}", keyCode: 124), client: client)
    check(!client.fullText().contains("\u{F703}"), "IMK RightArrow no PUA leak", "text=\(client.fullText().unicodeScalars.map { String(format: "%04X", $0.value) })")

    // Emoticon ":)" must produce ":)" not "ঃ)"
    client.reset()
    _ = ctrl.handle(makeKeyEvent(chars: ":", keyCode: 41), client: client)
    _ = ctrl.handle(makeKeyEvent(chars: ")", keyCode: 25), client: client)
    _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: client)
    checkEq(client.fullText().trimmingCharacters(in: .whitespaces), ":)", "IMK emoticon ':)'")

    // Hyphenated word "e-mail"
    client.reset()
    for ch in "e-mail" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: client)
    checkEq(client.fullText(), "ই-মেল ", "IMK hyphenated 'e-mail'")

    // A punctuation key must not revert a dictionary suggestion to raw phonetics.
    for (input, output) in [("porikkha.", "পরীক্ষা। "), ("prithibi,", "পৃথিবী, "), ("dr.", "ডঃ ")] {
        client.reset()
        for ch in input {
            _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client)
        }
        _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: client)
        checkEq(client.fullText(), output, "IMK punctuation \(input)")
    }

    // Escape cancels composition
    client.reset()
    for ch in "test" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    _ = ctrl.handle(makeKeyEvent(chars: "\u{1B}", keyCode: 53), client: client)
    checkEq(client.marked, "", "IMK Escape clears marked")
    checkEq(client.fullText(), "", "IMK Escape inserts nothing")

    // Backspace to empty
    client.reset()
    _ = ctrl.handle(makeKeyEvent(chars: "k", keyCode: 40), client: client)
    _ = ctrl.handle(makeKeyEvent(chars: "\u{7F}", keyCode: 51), client: client)
    checkEq(client.marked, "", "IMK Backspace clears marked")

    print("Testing alternate candidates")
    // Shift+Tab cycles backward
    client.reset()
    AvroSettings.shared.dictionarySuggestionsEnabled = true
    for ch in "am" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    let first = client.marked
    _ = ctrl.handle(makeKeyEvent(chars: "\t", keyCode: 48), client: client)
    let second = client.marked
    _ = ctrl.handle(makeKeyEvent(chars: "\u{19}", keyCode: 48, modifiers: [.shift]), client: client)
    let backToFirst = client.marked
    check(first != second, "IMK Tab cycles next", "first=\(first) second=\(second)")
    checkEq(backToFirst, first, "IMK Shift+Tab cycles prev")
    _ = ctrl.handle(makeKeyEvent(chars: "\u{1B}", keyCode: 53), client: client)

    print("Testing input menu")
    // Mode switch while composing must commit/clear marked text
    client.reset()
    for ch in "ami" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    let menu = ctrl.menu()!
    let probhatItem = menu.items.first(where: { $0.title == "Probhat" })
    check(probhatItem != nil, "Menu has Probhat")
    let joNuktaItem = menu.items.first(where: { $0.title.localizedCaseInsensitiveContains("nukta") })
    check(joNuktaItem != nil, "Menu has Jo-Nukta toggle")
    if let item = probhatItem {
        let command: NSDictionary = [kIMKCommandMenuItemName as String: item,
                                     kIMKCommandClientName as String: client]
        _ = ctrl.perform(item.action!, with: command)
    }
    check(AvroSettings.shared.mode == .probhat, "IMK command selects Probhat")
    checkEq(client.fullText(), "আমি", "Mode switch commits the previous spelling")
    checkEq(client.marked, "", "Mode switch clears marked text")
    AvroSettings.shared.mode = .phonetic

    // More boundary / shortcut / control-key tests through IMK
    client.reset()
    for ch in "ami" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    _ = ctrl.handle(makeKeyEvent(chars: "\u{F729}", keyCode: 115), client: client) // Home
    check(!client.fullText().contains("\u{F729}"), "IMK Home no PUA leak")
    checkEq(client.fullText(), "আমি", "IMK Home commits active word")

    client.reset()
    for ch in "ami" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    let cmdHandled = ctrl.handle(makeKeyEvent(chars: "c", keyCode: 8, modifiers: [.command]), client: client)
    check(!cmdHandled, "IMK Cmd+C passes through")
    checkEq(client.fullText(), "আমি", "IMK Cmd+C commits active word")

    client.reset()
    for ch in "ami" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    let optHandled = ctrl.handle(makeKeyEvent(chars: "é", keyCode: 14, modifiers: [.option]), client: client)
    check(!optHandled, "IMK Option key passes through")
    checkEq(client.fullText(), "আমি", "IMK Option commits active word")

    // More emoticons & hyphenated words
    for (inp, exp) in [(":-D", ":-D"), (":(", ":("), ("check-post", "চেকপোস্ট"), ("semi-final", "সেমি-ফাইনাল"), ("OK", "ওকে")] {
        client.reset()
        for ch in inp {
            let kc: UInt16 = ch == ":" ? 41 : 0
            _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: kc), client: client)
        }
        _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: client)
        checkEq(client.fullText(), exp + " ", "IMK AutoCorrect '\(inp)'")
    }

    // Punctuation boundary
    client.reset()
    for ch in "bangla!" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    checkEq(client.fullText(), "বাংলা!", "IMK boundary 'bangla!'")

    client.reset()
    for ch in "a)" { _ = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: client) }
    checkEq(client.fullText(), "আ)", "IMK boundary 'a)' not hijacked by emoticon prefix")

    print("Testing fixed-layout events")
    // Fixed layout IMK typing with punctuation + CapsLock ignored
    AvroSettings.shared.mode = .probhat
    client.reset()
    let quoteHandled = ctrl.handle(makeKeyEvent(chars: "'", keyCode: 0x27, modifiers: [.capsLock]), client: client)
    check(quoteHandled, "Probhat handles quote key")
    checkEq(client.fullText(), "'", "Probhat quote outputs literal apostrophe")
    let dquoteHandled = ctrl.handle(makeKeyEvent(chars: "\"", keyCode: 0x27, modifiers: [.shift]), client: client)
    check(dquoteHandled, "Probhat handles Shift+quote key")
    checkEq(client.fullText(), "'\"", "Probhat Shift+quote outputs literal double quote")

    AvroSettings.shared.mode = .munirOptima
    client.reset()
    _ = ctrl.handle(makeKeyEvent(chars: "E", keyCode: 0x0E, modifiers: [.shift]), client: client)
    checkEq(client.fullText(), "×", "Munir Optima Shift+E outputs Unicode multiply ×")

    AvroSettings.shared.mode = .national
    client.reset()
    _ = ctrl.handle(makeKeyEvent(chars: "&", keyCode: 0x1A, modifiers: [.shift]), client: client)
    checkEq(client.fullText(), "&", "National Shift+7 outputs literal &")

    // Buffer length guard (> 128 chars)
    AvroSettings.shared.mode = .phonetic
    client.reset()
    for _ in 0..<150 {
        _ = ctrl.handle(makeKeyEvent(chars: "a", keyCode: 0), client: client)
    }
    _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: client)
    check(client.fullText().count > 100, "IMK buffer length guard commits cleanly")

    print("Testing candidate panel")
    // Candidate panel smoke test with zero rect (must not crash & must place on screen)
    let panel = AvroCandidatePanel.shared
    let owner = ObjectIdentifier(ctrl)
    panel.update(owner: owner, rawInput: "bangla", candidates: ["বাংলা", "বাংলার"], selectedIndex: 0, near: .zero) { _ in }
    check(panel.isVisible, "Candidate panel becomes visible on update")
    check(panel.frame.width >= 200 && panel.frame.height >= 40, "Candidate panel has sensible frame")
    panel.hidePanel(ifOwnedBy: ObjectIdentifier(client)) // wrong owner -> should stay visible
    check(panel.isVisible, "Candidate panel ignores hide from non-owner")
    panel.hidePanel(ifOwnedBy: owner)
    check(!panel.isVisible, "Candidate panel hides for owner")

    // Verify bundle Info.plist configuration for macOS InputMethodKit UI panels & mode ID
    let info = Bundle.main.infoDictionary ?? [:]
    check((info["LSUIElement"] as? Bool) == true, "Info.plist sets LSUIElement = true")
    check((info["LSBackgroundOnly"] as? Bool) != true, "Info.plist avoids LSBackgroundOnly")
    check((info["NSPrincipalClass"] as? String) == "NSApplication", "Info.plist sets NSPrincipalClass = NSApplication")
    if let modeDict = (info["ComponentInputModeDict"] as? [String: Any])?["tsInputModeListKey"] as? [String: Any],
       let phonetic = modeDict["com.avro.inputmethod.AvroMac.phonetic"] as? [String: Any] {
        check((phonetic["TISInputSourceID"] as? String) == "com.avro.inputmethod.AvroMac.phonetic", "Info.plist sets TISInputSourceID")
    } else {
        check(false, "Info.plist contains phonetic mode dictionary")
    }

    // Verify nil-sender fallback routes to the active client from activateServer
    AvroSettings.shared.mode = .phonetic
    AvroSettings.shared.previewWindowEnabled = false
    client.reset()
    ctrl.activateServer(client)
    for ch in "ami" {
        let handled = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: nil)
        check(handled, "IMK nil-sender handles '\(ch)'")
    }
    checkEq(client.marked, "আমি", "IMK nil-sender sets marked text")
    _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: nil)
    checkEq(client.fullText(), "আমি ", "IMK nil-sender commits 'আমি '")

    // Verify non-text client does not swallow keystrokes
    let dummyObj = NSObject()
    let dummyCtrl = AvroInputController(server: server, delegate: nil, client: nil)!
    dummyCtrl.activateServer(dummyObj)
    let swallowed = dummyCtrl.handle(makeKeyEvent(chars: "a", keyCode: 0), client: dummyObj)
    check(!swallowed, "IMK does not swallow keys for non-IMKTextInput client")

    // Verify Objective-C forwarding proxy client works (where `as? IMKTextInput` fails
    // even though `responds(to:)` is true, mirroring real remote IMK IPC proxies)
    final class ForwardingTextProxy: NSObject {
        private let target: MockTextClient
        init(target: MockTextClient) { self.target = target }
        override func forwardingTarget(for aSelector: Selector!) -> Any? { target }
        override func responds(to aSelector: Selector!) -> Bool { target.responds(to: aSelector) }
        override func conforms(to aProtocol: Protocol) -> Bool { false }
    }
    let proxyClient = ForwardingTextProxy(target: client)
    check(!(proxyClient is IMKTextInput), "ForwardingTextProxy simulates failed protocol cast")
    client.reset()
    ctrl.activateServer(proxyClient)
    for ch in "bangla" {
        let handled = ctrl.handle(makeKeyEvent(chars: String(ch), keyCode: 0), client: proxyClient)
        check(handled, "IMK forwarding proxy handles '\(ch)'")
    }
    checkEq(client.marked, "বাংলা", "IMK forwarding proxy marked text for 'bangla'")
    _ = ctrl.handle(makeKeyEvent(chars: " ", keyCode: 49), client: proxyClient)
    checkEq(client.fullText(), "বাংলা ", "IMK forwarding proxy commits 'বাংলা '")

    _ = server
} else {
    check(false, "IMK test server started")
}

#else
print("Skipped macOS-only InputMethodKit and candidate panel tests.")
#endif

// MARK: - Summary

print("\nPASSED: \(passed), FAILED: \(failed)")
if let suite = ProcessInfo.processInfo.environment["AVRO_TEST_DEFAULTS_SUITE"],
   suite.hasPrefix("com.avro.tests.") {
    UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
}
if !failures.isEmpty {
    print("--- FAILURES ---")
    for f in failures.prefix(60) {
        print("  FAIL: \(f)")
    }
    if failures.count > 60 {
        print("  ... and \(failures.count - 60) more failures")
    }
    exit(1)
}
}
}
