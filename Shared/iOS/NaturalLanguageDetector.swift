import Foundation
import NaturalLanguage

/// On-device language detection using Apple's NaturalLanguage framework.
/// Runs only when the caller awaits it from a background/actor context; never
/// on the keyboard's key-handling main thread.
///
/// Iraqi Arabic is deliberately never auto-detected: it is an experimental
/// profile users select explicitly. Arabic script is mapped to Modern Standard
/// Arabic with an "approximate" flag when confidence is modest.
public struct NaturalLanguageDetector: LanguageDetector {
    public init() {}

    public func detect(_ text: String) async -> LanguageDetectionResult? {
        let trimmed = TextUtilities.trimmed(text)
        guard !trimmed.isEmpty else { return nil }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 6)
        let dominant = recognizer.dominantLanguage
        recognizer.reset()

        guard let language = dominant ?? hypotheses.max(by: { $0.value < $1.value })?.key else {
            return nil
        }
        guard let mapped = Self.supportedLanguageID(for: language) else {
            // Do not guess another language when the dominant language is not
            // one this app labels or translates. The UI asks for manual choice.
            return nil
        }
        let confidence = min(max(Double(hypotheses[language] ?? 0.5), 0), 1)
        return LanguageDetectionResult(
            languageID: mapped,
            confidence: confidence,
            isApproximate: confidence < 0.65
        )
    }

    static func supportedLanguageID(for language: NLLanguage) -> String? {
        let raw = language.rawValue
        if raw == "zh" || raw == "zh-Hans" {
            return "zh-Hans"
        }
        if raw.hasPrefix("zh-Hant") {
            return nil
        }
        // Only auto-detect languages in our catalog with an explicit Apple
        // identifier. Iraqi Arabic (ar-IQ) has none and is never auto-detected.
        return TranslationLanguage.catalog.first { $0.appleLanguageIdentifier == raw }?.id
    }
}
