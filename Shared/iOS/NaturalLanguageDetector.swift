import Foundation
import NaturalLanguage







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
        
        
        return TranslationLanguage.catalog.first { $0.appleLanguageIdentifier == raw }?.id
    }
}
