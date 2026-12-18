import Foundation

/// One saved translation. Used for optional local history and for favorites.
/// Nothing here is ever uploaded or written to logs.
public struct SavedTranslation: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sourceText: String
    public let translatedText: String
    public let sourceLanguageID: String
    public let targetLanguageID: String
    public let style: TranslationStyle
    public let engineName: String
    public let quality: TranslationQuality
    public let createdAt: Date
    /// Set only for history rows. Favorites store the timestamp in `createdAt`.
    public let fromHistory: Bool

    public init(
        id: UUID = UUID(),
        sourceText: String,
        translatedText: String,
        sourceLanguageID: String,
        targetLanguageID: String,
        style: TranslationStyle,
        engineName: String,
        quality: TranslationQuality,
        createdAt: Date = Date(),
        fromHistory: Bool = false
    ) {
        self.id = id
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.sourceLanguageID = sourceLanguageID
        self.targetLanguageID = targetLanguageID
        self.style = style
        self.engineName = engineName
        self.quality = quality
        self.createdAt = createdAt
        self.fromHistory = fromHistory
    }

    public init(result: TranslationResult, fromHistory: Bool = false, createdAt: Date = Date()) {
        self.init(
            sourceText: result.sourceText,
            translatedText: result.translatedText,
            sourceLanguageID: result.sourceLanguageID,
            targetLanguageID: result.targetLanguageID,
            style: result.style,
            engineName: result.engineName,
            quality: result.quality,
            createdAt: createdAt,
            fromHistory: fromHistory
        )
    }
}
