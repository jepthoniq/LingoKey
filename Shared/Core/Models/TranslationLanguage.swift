import Foundation

/// Text direction used by rendering code in the app and keyboard.
public enum TextDirection: String, Codable, Sendable {
    case ltr
    case rtl
}

/// A language the app knows how to label. Actual translation support is always
/// decided by an engine at runtime; being in this catalog is not a support claim.
public struct TranslationLanguage: Codable, Hashable, Identifiable, Sendable {
    public enum Script: String, Codable, Sendable {
        case latin, arabic, cyrillic, han, japanese, korean, devanagari
    }

    public let id: String
    public let bcp47: String
    public let englishName: String
    public let nativeName: String
    public let direction: TextDirection
    public let script: Script
    /// Experimental entries are never marketed as fully supported.
    public let isExperimental: Bool
    /// Identifier passed to Apple's Translation framework. `nil` means we do not
    /// claim the framework supports this language (for example Iraqi Arabic).
    public let appleLanguageIdentifier: String?
    /// Identifier used by the bundled offline phrasebook, when present.
    public let phrasebookIdentifier: String?

    public init(
        id: String,
        bcp47: String,
        englishName: String,
        nativeName: String,
        direction: TextDirection,
        script: Script,
        isExperimental: Bool = false,
        appleLanguageIdentifier: String? = nil,
        phrasebookIdentifier: String? = nil
    ) {
        self.id = id
        self.bcp47 = bcp47
        self.englishName = englishName
        self.nativeName = nativeName
        self.direction = direction
        self.script = script
        self.isExperimental = isExperimental
        self.appleLanguageIdentifier = appleLanguageIdentifier
        self.phrasebookIdentifier = phrasebookIdentifier
    }

    /// Display name that works reasonably inside both English and Arabic UI.
    public var displayName: String {
        nativeName == englishName ? englishName : "\(englishName) (\(nativeName))"
    }

    /// Arabic label used by the Arabic-first app interface. Kept separate from
    /// `englishName` so search and technical identifiers stay stable.
    public var arabicName: String {
        switch id {
        case "en": return "الإنجليزية"
        case "ar": return "العربية الفصحى"
        case "ar-IQ": return "العربية العراقية (تجريبية)"
        case "fr": return "الفرنسية"
        case "de": return "الألمانية"
        case "es": return "الإسبانية"
        case "tr": return "التركية"
        case "ru": return "الروسية"
        case "zh-Hans": return "الصينية المبسطة"
        case "ja": return "اليابانية"
        case "ko": return "الكورية"
        case "it": return "الإيطالية"
        case "pt": return "البرتغالية"
        case "hi": return "الهندية"
        default: return nativeName
        }
    }

    /// Country whose flag is shown next to the language name. Flags are only a
    /// visual label for a language, not a claim about where it is spoken.
    public var flagCountryCode: String? {
        switch id {
        case "en": return "GB"
        case "ar": return "SA"
        case "ar-IQ": return "IQ"
        case "fr": return "FR"
        case "de": return "DE"
        case "es": return "ES"
        case "tr": return "TR"
        case "ru": return "RU"
        case "zh-Hans": return "CN"
        case "ja": return "JP"
        case "ko": return "KR"
        case "it": return "IT"
        case "pt": return "PT"
        case "hi": return "IN"
        default: return nil
        }
    }

    /// Asset-catalog name of the flag image (FlagKit-derived, MIT).
    public var flagAssetName: String? {
        flagCountryCode.map { "flag_\($0)" }
    }

    /// English, Modern Standard Arabic, and a small experimental Iraqi Arabic
    /// profile. Other languages are listed so users can search and understand
    /// what the system engine may offer, but only engines decide availability.
    public static let catalog: [TranslationLanguage] = [
        TranslationLanguage(id: "en", bcp47: "en", englishName: "English", nativeName: "English",
                            direction: .ltr, script: .latin,
                            appleLanguageIdentifier: "en", phrasebookIdentifier: "en"),
        TranslationLanguage(id: "ar", bcp47: "ar", englishName: "Arabic (Modern Standard)", nativeName: "العربية الفصحى",
                            direction: .rtl, script: .arabic,
                            appleLanguageIdentifier: "ar", phrasebookIdentifier: "ar"),
        TranslationLanguage(id: "ar-IQ", bcp47: "ar-IQ", englishName: "Iraqi Arabic (experimental)", nativeName: "العامية العراقية",
                            direction: .rtl, script: .arabic, isExperimental: true,
                            appleLanguageIdentifier: nil, phrasebookIdentifier: "ar-IQ"),
        TranslationLanguage(id: "fr", bcp47: "fr", englishName: "French", nativeName: "Français",
                            direction: .ltr, script: .latin, appleLanguageIdentifier: "fr"),
        TranslationLanguage(id: "de", bcp47: "de", englishName: "German", nativeName: "Deutsch",
                            direction: .ltr, script: .latin, appleLanguageIdentifier: "de"),
        TranslationLanguage(id: "es", bcp47: "es", englishName: "Spanish", nativeName: "Español",
                            direction: .ltr, script: .latin, appleLanguageIdentifier: "es"),
        TranslationLanguage(id: "tr", bcp47: "tr", englishName: "Turkish", nativeName: "Türkçe",
                            direction: .ltr, script: .latin, appleLanguageIdentifier: "tr"),
        TranslationLanguage(id: "ru", bcp47: "ru", englishName: "Russian", nativeName: "Русский",
                            direction: .ltr, script: .cyrillic, appleLanguageIdentifier: "ru"),
        TranslationLanguage(id: "zh-Hans", bcp47: "zh-Hans", englishName: "Chinese (Simplified)", nativeName: "简体中文",
                            direction: .ltr, script: .han, appleLanguageIdentifier: "zh-Hans"),
        TranslationLanguage(id: "ja", bcp47: "ja", englishName: "Japanese", nativeName: "日本語",
                            direction: .ltr, script: .japanese, appleLanguageIdentifier: "ja"),
        TranslationLanguage(id: "ko", bcp47: "ko", englishName: "Korean", nativeName: "한국어",
                            direction: .ltr, script: .korean, appleLanguageIdentifier: "ko"),
        TranslationLanguage(id: "it", bcp47: "it", englishName: "Italian", nativeName: "Italiano",
                            direction: .ltr, script: .latin, appleLanguageIdentifier: "it"),
        TranslationLanguage(id: "pt", bcp47: "pt", englishName: "Portuguese", nativeName: "Português",
                            direction: .ltr, script: .latin, appleLanguageIdentifier: "pt"),
        TranslationLanguage(id: "hi", bcp47: "hi", englishName: "Hindi", nativeName: "हिन्दी",
                            direction: .ltr, script: .devanagari, appleLanguageIdentifier: "hi")
    ]

    /// Languages that have a real, bundled keyboard layout.
    public static let keyboardLayoutIDs: [String] = ["en", "ar"]

    /// Languages the bundled phrasebook can actually route. Used to keep
    /// keyboard menus honest even before an engine is queried.
    public static let phrasebookLanguageIDs: [String] = ["en", "ar", "ar-IQ"]

    public static func language(for id: String) -> TranslationLanguage? {
        catalog.first { $0.id == id }
    }

    public static func language(forAppleIdentifier identifier: String) -> TranslationLanguage? {
        catalog.first { $0.appleLanguageIdentifier == identifier }
    }

    public static var english: TranslationLanguage { language(for: "en")! }
    public static var arabic: TranslationLanguage { language(for: "ar")! }
    public static var iraqiArabic: TranslationLanguage { language(for: "ar-IQ")! }
}

/// Identifies a directed language pair.
public struct LanguagePair: Hashable, Codable, Sendable {
    public let sourceID: String
    public let targetID: String

    public init(sourceID: String, targetID: String) {
        self.sourceID = sourceID
        self.targetID = targetID
    }

    public var reversed: LanguagePair {
        LanguagePair(sourceID: targetID, targetID: sourceID)
    }
}
