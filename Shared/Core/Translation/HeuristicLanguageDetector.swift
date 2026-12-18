import Foundation

/// Pure Swift fallback detector. It only distinguishes Arabic script from
/// Latin script and always marks results as approximate, so the UI can prompt
/// for manual source selection when it matters. On iOS, `NaturalLanguageDetector`
/// replaces this as the primary detector.
public struct HeuristicLanguageDetector: LanguageDetector {
    public init() {}

    public func detect(_ text: String) async -> LanguageDetectionResult? {
        let trimmed = TextUtilities.trimmed(text)
        guard !trimmed.isEmpty else { return nil }

        var arabic = 0
        var latin = 0
        for scalar in trimmed.unicodeScalars {
            if TextUtilities.isStrongRTL(scalar) {
                arabic += 1
            } else if (0x0041...0x005A).contains(scalar.value) || (0x0061...0x007A).contains(scalar.value)
                        || (0x00C0...0x024F).contains(scalar.value) {
                latin += 1
            }
        }
        if arabic == 0 && latin == 0 { return nil }
        if arabic >= latin {
            return LanguageDetectionResult(languageID: "ar", confidence: 0.6, isApproximate: true)
        }
        return LanguageDetectionResult(languageID: "en", confidence: 0.4, isApproximate: true)
    }
}
