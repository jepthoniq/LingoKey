import Foundation

/// Contract every translation backend implements. Engines must never perform
/// work on the caller's main thread; callers await them from background tasks.
public protocol TranslationEngine: Sendable {
    /// Stable identifier stored in preferences and shown in routing reports.
    var id: String { get }
    var displayName: String { get }
    var kind: EngineKind { get }
    var isOffline: Bool { get }
    /// Short, factual UI description (English; localized labels are layered on
    /// top by the host app where needed).
    var engineDescription: String { get }

    func availability() async -> EngineAvailability

    /// Optional pair-specific availability. Engines whose readiness depends on
    /// the directed language pair (for example Apple system translation) should
    /// override this; the registry always asks with the pair being routed.
    func availability(for pair: LanguagePair) async -> EngineAvailability

    /// Describes what the engine can genuinely do for a directed pair. Engines
    /// must not claim a language or dialect they cannot serve.
    func capabilities(for pair: LanguagePair) async -> EngineCapabilities

    func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput

    /// Best-effort cancellation of in-flight work. Must be safe to call at any
    /// time, including when nothing is running.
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
            return "The bundled phrasebook file is missing."
        case .invalidDataset(let reason):
            return "The bundled phrasebook could not be read: \(reason)"
        }
    }
}
