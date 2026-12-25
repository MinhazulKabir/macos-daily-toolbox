import Foundation

/// Exact Unicode Bangla character constants ported from Windows Avro Keyboard (BanglaChars.pas).
enum BanglaChars {
    // Unusual Bangla Characters
    static let b_Vocalic_L = "\u{098C}"
    static let b_Vocalic_LL = "\u{09E1}"
    static let b_Vocalic_RR = "\u{09E0}"
    static let b_Vocalic_RR_Kar = "\u{09C4}"
    static let b_Vocalic_L_Kar = "\u{09E2}"
    static let b_Vocalic_LL_Kar = "\u{09E3}"
    static let b_Nukta = "\u{09BC}"
    static let b_Avagraha = "\u{09BD}"
    static let b_LengthMark = "\u{09D7}"

    // Bangla Numbers
    static let b_0 = "\u{09E6}"
    static let b_1 = "\u{09E7}"
    static let b_2 = "\u{09E8}"
    static let b_3 = "\u{09E9}"
    static let b_4 = "\u{09EA}"
    static let b_5 = "\u{09EB}"
    static let b_6 = "\u{09EC}"
    static let b_7 = "\u{09ED}"
    static let b_8 = "\u{09EE}"
    static let b_9 = "\u{09EF}"

    // Bangla Vowels and Kars
    static let b_A = "\u{0985}"
    static let b_AA = "\u{0986}"
    static let b_AAkar = "\u{09BE}"
    static let b_I = "\u{0987}"
    static let b_II = "\u{0988}"
    static let b_IIkar = "\u{09C0}"
    static let b_Ikar = "\u{09BF}"
    static let b_U = "\u{0989}"
    static let b_Ukar = "\u{09C1}"
    static let b_UU = "\u{098A}"
    static let b_UUkar = "\u{09C2}"
    static let b_RRI = "\u{098B}"
    static let b_RRIkar = "\u{09C3}"
    static let b_E = "\u{098F}"
    static let b_Ekar = "\u{09C7}"
    static let b_O = "\u{0993}"
    static let b_OI = "\u{0990}"
    static let b_OIkar = "\u{09C8}"
    static let b_Okar = "\u{09CB}"
    static let b_OU = "\u{0994}"
    static let b_OUkar = "\u{09CC}"

    // Bangla Consonants
    static let b_Anushar = "\u{0982}"
    static let b_B = "\u{09AC}"
    static let b_Bh = "\u{09AD}"
    static let b_Bisharga = "\u{0983}"
    static let b_C = "\u{099A}"
    static let b_CH = "\u{099B}"
    static let b_Chandra = "\u{0981}"
    static let b_D = "\u{09A6}"
    static let b_Dd = "\u{09A1}"
    static let b_Ddh = "\u{09A2}"
    static let b_Dh = "\u{09A7}"
    static let b_G = "\u{0997}"
    static let b_GH = "\u{0998}"
    static let b_H = "\u{09B9}"
    static let b_J = "\u{099C}"
    static let b_JH = "\u{099D}"
    static let b_K = "\u{0995}"
    static let b_KH = "\u{0996}"
    static let b_L = "\u{09B2}"
    static let b_M = "\u{09AE}"
    static let b_N = "\u{09A8}"
    static let b_NGA = "\u{0999}"
    static let b_Nn = "\u{09A3}"
    static let b_NYA = "\u{099E}"
    static let b_P = "\u{09AA}"
    static let b_Ph = "\u{09AB}"
    static let b_R = "\u{09B0}"
    static let b_Rr = "\u{09DC}"
    static let b_Rrh = "\u{09DD}"
    static let b_S = "\u{09B8}"
    static let b_Sh = "\u{09B6}"
    static let b_Ss = "\u{09B7}"
    static let b_T = "\u{09A4}"
    static let b_Th = "\u{09A5}"
    static let b_Tt = "\u{099F}"
    static let b_Tth = "\u{09A0}"
    static let b_Y = "\u{09DF}"
    static let b_Z = "\u{09AF}"
    static let b_Khandatta = "\u{09CE}"

    // Bangla Others
    static let b_Dari = "\u{0964}"
    static let b_Hasanta = "\u{09CD}"
    static let b_Taka = "\u{09F3}"
    static let ZWJ = "\u{200D}"
    static let ZWNJ = "\u{200C}"

    static let pureConsonants: Set<Character> = Set([
        "ব", "ভ", "চ", "ছ", "দ", "ড", "ঢ", "ধ", "গ", "ঘ", "হ",
        "জ", "ঝ", "ক", "খ", "ল", "ম", "ন", "ঙ", "ণ", "ঞ", "প",
        "ফ", "র", "ড়", "ঢ়", "স", "শ", "ষ", "ত", "থ", "ট", "ঠ",
        "য", "য়", "ৎ", "ৰ", "ৱ"
    ])

    static let kars: Set<Character> = Set([
        "\u{09BE}", "\u{09BF}", "\u{09C0}", "\u{09C1}", "\u{09C2}",
        "\u{09C3}", "\u{09C7}", "\u{09C8}", "\u{09CB}", "\u{09CC}",
        "\u{09C4}", "\u{09E2}", "\u{09E3}"
    ])
}
