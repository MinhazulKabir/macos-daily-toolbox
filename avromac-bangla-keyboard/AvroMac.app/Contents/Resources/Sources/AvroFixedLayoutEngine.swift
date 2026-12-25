import Foundation

struct AvroLayoutData: Codable {
    let name: String
    let version: String
    let developer: String
    let comment: String
    let keys: [String: String]
}

/// Maps macOS hardware keyCodes + modifiers (Shift / Option) to OmicronLab's official
/// fixed layouts (Probhat, National/Jatiya, Avro Easy, Bornona, Munir Optima).
final class AvroFixedLayoutEngine {
    static let shared = AvroFixedLayoutEngine()
    private var layouts: [String: AvroLayoutData] = [:]

    // macOS ANSI Virtual KeyCodes -> Windows Avro .avrolayout key stems
    private let keyCodeToStem: [UInt16: String] = [
        0x00: "Key_A", 0x0B: "Key_B", 0x08: "Key_C", 0x02: "Key_D",
        0x0E: "Key_E", 0x03: "Key_F", 0x05: "Key_G", 0x04: "Key_H",
        0x22: "Key_I", 0x26: "Key_J", 0x28: "Key_K", 0x25: "Key_L",
        0x2E: "Key_M", 0x2D: "Key_N", 0x1F: "Key_O", 0x23: "Key_P",
        0x0C: "Key_Q", 0x0F: "Key_R", 0x01: "Key_S", 0x11: "Key_T",
        0x20: "Key_U", 0x09: "Key_V", 0x0D: "Key_W", 0x07: "Key_X",
        0x10: "Key_Y", 0x06: "Key_Z",

        0x1D: "Key_0", 0x12: "Key_1", 0x13: "Key_2", 0x14: "Key_3",
        0x15: "Key_4", 0x17: "Key_5", 0x16: "Key_6", 0x1A: "Key_7",
        0x1C: "Key_8", 0x19: "Key_9",

        0x32: "Key_OEM3",   // ` ~
        0x1B: "Key_MINUS",  // - _
        0x18: "Key_PLUS",   // = +
        0x21: "Key_OEM4",   // [ {
        0x1E: "Key_OEM6",   // ] }
        0x2A: "Key_OEM5",   // \ |
        0x29: "Key_OEM1",   // ; :
        0x27: "Key_OEM7",   // ' "
        0x2B: "Key_COMMA",  // , <
        0x2F: "Key_PERIOD", // . >
        0x2C: "Key_OEM2",   // / ?

        // Numpad
        0x52: "Num0", 0x53: "Num1", 0x54: "Num2", 0x55: "Num3",
        0x56: "Num4", 0x57: "Num5", 0x58: "Num6", 0x59: "Num7",
        0x5B: "Num8", 0x5C: "Num9",
        0x45: "NumAdd", 0x41: "NumDecimal", 0x4B: "NumDivide",
        0x43: "NumMultiply", 0x4E: "NumSubtract"
    ]

    private init() {
        loadLayouts()
    }

    private func loadLayouts() {
        guard let layoutsDir = Bundle.main.url(forResource: "layouts", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: layoutsDir, includingPropertiesForKeys: nil) else {
            return
        }
        let decoder = JSONDecoder()
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let raw = try? decoder.decode(AvroLayoutData.self, from: data) else {
                continue
            }
            let sanitizedKeys = raw.keys.mapValues { Self.decodeEntities($0) }
            layouts[raw.name] = AvroLayoutData(
                name: raw.name,
                version: raw.version,
                developer: raw.developer,
                comment: Self.decodeEntities(raw.comment),
                keys: sanitizedKeys
            )
        }
    }

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") || text.contains("\u{F0B4}") else { return text }
        return text
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\u{F0B4}", with: "\u{00D7}")
    }

    var availableLayoutNames: [String] {
        layouts.keys.sorted()
    }

    func translate(keyCode: UInt16, shift: Bool, option: Bool, mode: AvroKeyboardMode) -> String? {
        guard let layout = layouts[mode.rawValue] else { return nil }
        guard let stem = keyCodeToStem[keyCode] else { return nil }

        // Numpad keys don't have Shift/AltGr suffixes
        if stem.hasPrefix("Num") {
            return layout.keys[stem]
        }

        let suffix: String
        if shift && option {
            suffix = "_ShiftAltGr"
        } else if option {
            suffix = "_AltGr"
        } else if shift {
            suffix = "_Shift"
        } else {
            suffix = "_Normal"
        }

        return layout.keys[stem + suffix]
    }
}
