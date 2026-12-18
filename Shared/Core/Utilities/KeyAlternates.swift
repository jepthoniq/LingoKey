import Foundation

/// Long-press alternates for character keys, mirroring the useful subset of
/// the stock iOS keyboard: accented Latin letters and Arabic hamza/letter
/// variants. Pure data so it stays testable on Linux.
public enum KeyAlternates {
    /// Full group for the character, including the character itself. The
    /// caller shows the group in a popup and inserts whichever item the user
    /// selects. Returns an empty array when the key has no alternates.
    public static func alternates(for character: String, language: KeyboardLanguage) -> [String] {
        switch language {
        case .english:
            let lowered = character.lowercased()
            guard let group = englishGroups[lowered] else { return [] }
            if character == lowered { return group }
            return group.map { $0.uppercased() }
        case .arabic:
            return arabicGroups.first { $0.contains(character) } ?? []
        }
    }

    private static let englishGroups: [String: [String]] = [
        "a": ["a", "à", "á", "â", "ä", "æ", "ã", "å", "ā"],
        "c": ["c", "ç", "ć", "č"],
        "d": ["d", "ð"],
        "e": ["e", "è", "é", "ê", "ë", "ē", "ė", "ę"],
        "g": ["g", "ğ"],
        "i": ["i", "î", "ï", "í", "ī", "ì"],
        "l": ["l", "ł"],
        "n": ["n", "ñ", "ń"],
        "o": ["o", "ô", "ö", "ò", "ó", "œ", "ø", "ō", "õ"],
        "s": ["s", "ß", "ś", "š"],
        "t": ["t", "þ"],
        "u": ["u", "û", "ü", "ù", "ú", "ū"],
        "y": ["y", "ÿ"],
        "z": ["z", "ž", "ź", "ż"]
    ]

    private static let arabicGroups: [[String]] = [
        ["ا", "أ", "إ", "آ", "ٱ"],
        ["و", "ؤ"],
        ["ي", "ئ"],
        ["ى", "ئ"],
        ["ه", "ة"],
        ["ة", "ه"],
        ["د", "ذ"],
        ["ذ", "د"],
        ["ر", "ز"],
        ["ز", "ر"],
        ["س", "ش"],
        ["ش", "س"],
        ["ص", "ض"],
        ["ض", "ص"],
        ["ط", "ظ"],
        ["ظ", "ط"],
        ["ع", "غ"],
        ["غ", "ع"],
        ["ف", "ق"],
        ["ق", "ف"],
        ["ل", "لا"],
        ["ب", "پ"],
        ["ج", "چ"],
        ["ك", "گ"]
    ]
}
