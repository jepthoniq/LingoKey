import Foundation

/// Pure keyboard layout data. UIKit views render this; unit tests verify the
/// rows without needing a UIKit host. All layouts are original, built from
/// standard Arabic and Latin keyboard conventions.

public enum KeyboardLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case arabic = "ar"

    public var translationLanguageID: String { rawValue }
    public var displayCode: String { self == .arabic ? "ع" : "EN" }
    public var other: KeyboardLanguage { self == .arabic ? .english : .arabic }
}

public enum KeyboardPage: String, Equatable, Sendable {
    case letters
    case numbers
    case symbols
    /// Secondary Arabic page with harakat and hamza forms.
    case arabicDiacritics
}

public enum KeyKind: Equatable, Sendable {
    case character(String)
    case shift
    case backspace
    case globe
    case modeSwitch
    case layoutSwitch
    case diacritics
    case translationBubble
    case space
    case returnKey

    public var isCharacter: Bool {
        if case .character = self { return true }
        return false
    }
}

public struct KeySpec: Equatable, Sendable {
    public let kind: KeyKind
    public let label: String
    public let widthWeight: Double

    public init(kind: KeyKind, label: String, widthWeight: Double = 1.0) {
        self.kind = kind
        self.label = label
        self.widthWeight = widthWeight
    }
}

public struct KeyboardRowSpec: Equatable, Sendable {
    public let keys: [KeySpec]

    public init(_ keys: [KeySpec]) {
        self.keys = keys
    }
}

public struct KeyboardLayoutSpec: Equatable, Sendable {
    public let language: KeyboardLanguage
    public let page: KeyboardPage
    /// True for layouts authored right-to-left. LingoKey currently keeps the
    /// standard left-to-right key order for both languages, so this is false;
    /// the renderer supports it if a future layout needs it.
    public let contentIsRTL: Bool
    public let rows: [KeyboardRowSpec]

    public var characterKeys: [String] {
        rows.flatMap { row in
            row.keys.compactMap { key -> String? in
                if case .character(let value) = key.kind { return value }
                return nil
            }
        }
    }
}

public enum KeyboardLayoutProvider {
    public static let englishLetterRow1 = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
    public static let englishLetterRow2 = ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
    public static let englishLetterRow3 = ["z", "x", "c", "v", "b", "n", "m"]

    public static let arabicLetterRow1 = ["ض", "ص", "ث", "ق", "ف", "غ", "ع", "ه", "خ", "ح", "ج"]
    public static let arabicLetterRow2 = ["ش", "س", "ي", "ب", "ل", "ا", "ت", "ن", "م", "ك", "ط"]
    public static let arabicLetterRow3 = ["ء", "ظ", "ة", "ذ", "د", "ز", "ر", "و", "س"]

    public static let arabicDiacriticRow1 = ["َ", "ُ", "ِ", "ً", "ٌ", "ٍ", "ْ", "ّ", "ٰ", "ـ", "أ", "إ"]
    public static let arabicDiacriticRow2 = ["آ", "ٱ", "چ", "گ", "پ", "ژ", "ڤ", "ة", "ى", "ؤ", "ئ"]
    /// Extra Arabic-script letters useful for Arabic-script spelling and loanwords.
    public static let arabicDiacriticRow3 = ["ذ", "ر", "ز", "و", "ء", "لا", "ظ", "ط", "ض", "ص", "ث"]

    public static let englishNumberRow1 = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    public static let englishNumberRow2 = ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
    public static let englishSymbolRow1 = ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]
    public static let englishSymbolRow2 = ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"]

    public static let arabicNumberRow1 = ["١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩", "٠"]
    public static let arabicNumberRow2 = ["؟", "!", "،", "؛", ":", "-", "(", ")", "/", "@"]
    public static let arabicSymbolRow1 = ["€", "£", "$", "¥", "﷼", "٪", "#", "&", "*", "="]
    public static let arabicSymbolRow2 = ["~", "<", ">", "|", "_", "\\", "/", "@", "^", "•"]

    public static func layout(
        language: KeyboardLanguage,
        page: KeyboardPage,
        needsGlobe: Bool = true,
        shifted: Bool = false
    ) -> KeyboardLayoutSpec {
        let normalizedPage = normalizedPageForLanguage(language, page: page)
        // The Arabic key rows are shown in the standard left-to-right key
        // order used by the iOS keyboard (the text itself is still RTL), so
        // rows are never reversed by the renderer.
        let contentIsRTL = false
        let rows: [KeyboardRowSpec]
        switch (language, normalizedPage) {
        case (.english, .letters):
            rows = englishLetterRows(shifted: shifted)
        case (.english, .numbers):
            rows = englishNumberRows()
        case (.english, .symbols):
            rows = englishSymbolRows()
        case (.arabic, .letters):
            rows = arabicLetterRows()
        case (.arabic, .arabicDiacritics):
            rows = arabicDiacriticRows()
        case (.arabic, .numbers):
            rows = arabicNumberRows()
        case (.arabic, .symbols):
            rows = arabicSymbolRows()
        default:
            rows = englishLetterRows(shifted: shifted)
        }
        let bottom = bottomRow(language: language, page: normalizedPage, needsGlobe: needsGlobe)
        return KeyboardLayoutSpec(language: language, page: normalizedPage, contentIsRTL: contentIsRTL, rows: rows + [bottom])
    }

    public static func normalizedPageForLanguage(_ language: KeyboardLanguage, page: KeyboardPage) -> KeyboardPage {
        if page == .arabicDiacritics && language != .arabic { return .letters }
        return page
    }

    /// The mode key cycles letters -> numbers -> symbols -> letters.
    public static func nextPage(after page: KeyboardPage, language: KeyboardLanguage) -> KeyboardPage {
        switch page {
        case .letters, .arabicDiacritics: return .numbers
        case .numbers: return .symbols
        case .symbols: return .letters
        }
    }

    public static func modeKeyLabel(language: KeyboardLanguage, page: KeyboardPage) -> String {
        switch page {
        case .letters, .arabicDiacritics:
            return language == .arabic ? "١٢٣" : "123"
        case .numbers:
            // From numbers, the next page is symbols.
            return "#+="
        case .symbols:
            // From symbols, the next page is letters again.
            return "ABC"
        }
    }

    // MARK: - Rows

    private static func characterKeys(_ values: [String], weight: Double = 1.0) -> [KeySpec] {
        values.map { KeySpec(kind: .character($0), label: $0, widthWeight: weight) }
    }

    private static func englishLetterRows(shifted: Bool) -> [KeyboardRowSpec] {
        let row1 = characterKeys(englishLetterRow1).map { key -> KeySpec in
            guard case .character(let value) = key.kind else { return key }
            return KeySpec(kind: .character(value), label: shifted ? value.uppercased() : value)
        }
        let row2 = characterKeys(englishLetterRow2).map { key -> KeySpec in
            guard case .character(let value) = key.kind else { return key }
            return KeySpec(kind: .character(value), label: shifted ? value.uppercased() : value)
        }
        let row3: [KeySpec] = [KeySpec(kind: .shift, label: "shift", widthWeight: 1.5)]
            + englishLetterRow3.map { value in
                KeySpec(kind: .character(value), label: shifted ? value.uppercased() : value)
            }
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 1.5)]
        return [KeyboardRowSpec(row1), KeyboardRowSpec(row2), KeyboardRowSpec(row3)]
    }

    private static func englishNumberRows() -> [KeyboardRowSpec] {
        let row3: [KeySpec] = ["(", ")", ".", ",", "?", "!", "'", "\""]
            .map { KeySpec(kind: .character($0), label: $0, widthWeight: 1.0) }
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 1.5)]
        return [
            KeyboardRowSpec(characterKeys(englishNumberRow1)),
            KeyboardRowSpec(characterKeys(englishNumberRow2)),
            KeyboardRowSpec(row3)
        ]
    }

    private static func englishSymbolRows() -> [KeyboardRowSpec] {
        let row3: [KeySpec] = ["(", ")", ".", ",", "?", "!", "'", "\""]
            .map { KeySpec(kind: .character($0), label: $0, widthWeight: 1.0) }
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 1.5)]
        return [
            KeyboardRowSpec(characterKeys(englishSymbolRow1)),
            KeyboardRowSpec(characterKeys(englishSymbolRow2)),
            KeyboardRowSpec(row3)
        ]
    }

    private static func arabicLetterRows() -> [KeyboardRowSpec] {
        let row1 = characterKeys(arabicLetterRow1)
        let row2 = characterKeys(arabicLetterRow2)
        // Backspace is wider so the shortest row fills the same total width as
        // the 11-key rows above it (no side gaps).
        let row3: [KeySpec] = characterKeys(arabicLetterRow3)
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 2.0)]
        return [KeyboardRowSpec(row1), KeyboardRowSpec(row2), KeyboardRowSpec(row3)]
    }

    private static func arabicDiacriticRows() -> [KeyboardRowSpec] {
        // Secondary page: harakat, hamza forms, and Arabic-script letters that
        // are common in spelling and loanwords.
        let row1 = characterKeys(arabicDiacriticRow1)
        let row2 = characterKeys(arabicDiacriticRow2)
        let row3: [KeySpec] = characterKeys(arabicDiacriticRow3)
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 1.0)]
        return [KeyboardRowSpec(row1), KeyboardRowSpec(row2), KeyboardRowSpec(row3)]
    }

    private static func arabicNumberRows() -> [KeyboardRowSpec] {
        let row3: [KeySpec] = ["(", ")", "٫", "٬", "!", "?"]
            .map { KeySpec(kind: .character($0), label: $0, widthWeight: 1.0) }
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 1.5)]
        return [
            KeyboardRowSpec(characterKeys(arabicNumberRow1)),
            KeyboardRowSpec(characterKeys(arabicNumberRow2)),
            KeyboardRowSpec(row3)
        ]
    }

    private static func arabicSymbolRows() -> [KeyboardRowSpec] {
        let row3: [KeySpec] = ["(", ")", "٫", "٬", "!", "?"]
            .map { KeySpec(kind: .character($0), label: $0, widthWeight: 1.0) }
            + [KeySpec(kind: .backspace, label: "delete", widthWeight: 1.5)]
        return [
            KeyboardRowSpec(characterKeys(arabicSymbolRow1)),
            KeyboardRowSpec(characterKeys(arabicSymbolRow2)),
            KeyboardRowSpec(row3)
        ]
    }

    private static func bottomRow(language: KeyboardLanguage, page: KeyboardPage, needsGlobe: Bool) -> KeyboardRowSpec {
        var keys: [KeySpec] = []
        if needsGlobe {
            keys.append(KeySpec(kind: .globe, label: "globe", widthWeight: 1.15))
        }
        keys.append(KeySpec(kind: .modeSwitch, label: modeKeyLabel(language: language, page: page), widthWeight: 1.15))
        keys.append(KeySpec(kind: .translationBubble, label: "translation", widthWeight: 1.05))
        keys.append(KeySpec(kind: .space, label: "space", widthWeight: 3.4))
        keys.append(KeySpec(kind: .layoutSwitch, label: language.other.displayCode, widthWeight: 1.05))
        if language == .arabic && (page == .letters || page == .arabicDiacritics) {
            keys.append(KeySpec(kind: .diacritics, label: "◌", widthWeight: 1.2))
        }
        keys.append(KeySpec(kind: .returnKey, label: "return", widthWeight: 1.9))
        return KeyboardRowSpec(keys)
    }
}
