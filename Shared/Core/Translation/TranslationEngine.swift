import Foundation



public protocol TranslationEngine: Sendable {
    
    var id: String { get }
    var displayName: String { get }
    var kind: EngineKind { get }
    var isOffline: Bool { get }
    
    
    var engineDescription: String { get }

    func availability() async -> EngineAvailability

    
    
    
    func availability(for pair: LanguagePair) async -> EngineAvailability

    
    
    func capabilities(for pair: LanguagePair) async -> EngineCapabilities

    func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput

    
    
    func cancelAll() async
}

public extension TranslationEngine {
    func cancelAll() async {}

    func availability(for pair: LanguagePair) async -> EngineAvailability {
        await availability()
    }
}

public enum PhrasebookError: Error, Equatable, LocalizedError, Sendable {
    case resourceMissing
    case invalidDataset(String)

    public var errorDescription: String? {
        switch self {
        case .resourceMissing:
            return "ملف كتاب العبارات المضمّن مفقود."
        case .invalidDataset(let reason):
            return "تعذّرت قراءة كتاب العبارات المضمّن: \(reason)"
        }
    }
}
