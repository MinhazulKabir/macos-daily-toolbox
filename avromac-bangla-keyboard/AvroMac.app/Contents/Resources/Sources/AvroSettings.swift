import Foundation

enum AvroKeyboardMode: String, CaseIterable {
    case phonetic = "Avro Phonetic"
    case probhat = "Probhat"
    case national = "National (Jatiya)"
    case avroEasy = "Avro Easy"
    case bornona = "Bornona"
    case munirOptima = "Munir Optima (uni)"

    var isFixedLayout: Bool {
        return self != .phonetic
    }
}

final class AvroSettings {
    static let shared = AvroSettings()
    private let defaults: UserDefaults = {
        if let suite = ProcessInfo.processInfo.environment["AVRO_TEST_DEFAULTS_SUITE"],
           suite.hasPrefix("com.avro.tests."), let defaults = UserDefaults(suiteName: suite) {
            return defaults
        }
        return .standard
    }()
    private let lock = NSLock()

    static let minFontSize: CGFloat = 11.0
    static let maxFontSize: CGFloat = 28.0
    static let defaultFontSize: CGFloat = 15.0

    private enum Keys {
        static let mode = "avro_keyboard_mode"
        static let autoCorrect = "avro_autocorrect_enabled"
        static let previewWindow = "avro_preview_window_enabled"
        static let dictionarySuggestions = "avro_dictionary_suggestions_enabled"
        static let enableJoNukta = "avro_enable_jo_nukta"
        static let previewFontSize = "avro_preview_font_size"
        static let strictDictionaryOnly = "avro_strict_dictionary_only"
    }

    var mode: AvroKeyboardMode {
        get {
            lock.lock(); defer { lock.unlock() }
            if let raw = defaults.string(forKey: Keys.mode),
               let m = AvroKeyboardMode(rawValue: raw) {
                return m
            }
            return .phonetic
        }
        set {
            lock.lock(); defer { lock.unlock() }
            defaults.set(newValue.rawValue, forKey: Keys.mode)
        }
    }

    var autoCorrectEnabled: Bool {
        get {
            lock.lock(); defer { lock.unlock() }
            if defaults.object(forKey: Keys.autoCorrect) == nil { return true }
            return defaults.bool(forKey: Keys.autoCorrect)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            defaults.set(newValue, forKey: Keys.autoCorrect)
        }
    }

    var previewWindowEnabled: Bool {
        get {
            lock.lock(); defer { lock.unlock() }
            if defaults.object(forKey: Keys.previewWindow) == nil { return true }
            return defaults.bool(forKey: Keys.previewWindow)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            defaults.set(newValue, forKey: Keys.previewWindow)
        }
    }

    var dictionarySuggestionsEnabled: Bool {
        get {
            lock.lock(); defer { lock.unlock() }
            if defaults.object(forKey: Keys.dictionarySuggestions) == nil { return true }
            return defaults.bool(forKey: Keys.dictionarySuggestions)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            defaults.set(newValue, forKey: Keys.dictionarySuggestions)
        }
    }

    var strictDictionaryOnly: Bool {
        get {
            lock.lock(); defer { lock.unlock() }
            if defaults.object(forKey: Keys.strictDictionaryOnly) == nil { return true }
            return defaults.bool(forKey: Keys.strictDictionaryOnly)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            defaults.set(newValue, forKey: Keys.strictDictionaryOnly)
        }
    }

    var enableJoNukta: Bool {
        get {
            lock.lock(); defer { lock.unlock() }
            return defaults.bool(forKey: Keys.enableJoNukta)
        }
        set {
            lock.lock(); defer { lock.unlock() }
            defaults.set(newValue, forKey: Keys.enableJoNukta)
        }
    }

    var previewFontSize: CGFloat {
        get {
            lock.lock(); defer { lock.unlock() }
            let val = defaults.double(forKey: Keys.previewFontSize)
            if val <= 0 { return Self.defaultFontSize }
            return min(Self.maxFontSize, max(Self.minFontSize, CGFloat(val)))
        }
        set {
            lock.lock(); defer { lock.unlock() }
            let clamped = min(Self.maxFontSize, max(Self.minFontSize, newValue))
            defaults.set(Double(clamped), forKey: Keys.previewFontSize)
        }
    }
}
