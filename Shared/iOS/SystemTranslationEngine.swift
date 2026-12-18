import Foundation
import Translation

/// Host-app adapter for Apple's system Translation framework (iOS 18+).
///
/// Capability/availability checks are real calls into `LanguageAvailability`.
/// Actual translation is performed by `SystemTranslationCoordinator` through
/// SwiftUI's `.translationTask` modifier, because that is the only documented
/// session entry point on iOS 18. This adapter is never registered in the
/// keyboard extension and never claims to work in the Simulator.
public final class SystemTranslationEngine: TranslationEngine, @unchecked Sendable {
    public static let engineID = "apple.translation"

    public let id: String = SystemTranslationEngine.engineID
    public let displayName: String = "Apple Translation (system)"
    public let kind: EngineKind = .system
    public let isOffline: Bool = false
    public let engineDescription: String = "General-purpose translation provided by iOS 18+ inside the LingoKey app. Availability depends on the language pair and iOS-managed language downloads. Not available in the keyboard extension or in the iOS Simulator."

    public init() {}

    public func availability() async -> EngineAvailability {
        #if targetEnvironment(simulator)
        return .unavailable("Apple's Translation framework doesn't run in the iOS Simulator. Use a physical device to test system translation.")
        #else
        return .ready
        #endif
    }

    public func availability(for pair: LanguagePair) async -> EngineAvailability {
        #if targetEnvironment(simulator)
        return .unavailable("Apple's Translation framework doesn't run in the iOS Simulator. Use a physical device to test system translation.")
        #else
        guard let sourceIdentifier = TranslationLanguage.language(for: pair.sourceID)?.appleLanguageIdentifier,
              let targetIdentifier = TranslationLanguage.language(for: pair.targetID)?.appleLanguageIdentifier else {
            return .unavailable("Apple Translation does not support one of these languages.")
        }
        let availability = LanguageAvailability()
        let status = await availability.status(
            from: Locale.Language(identifier: sourceIdentifier),
            to: Locale.Language(identifier: targetIdentifier)
        )
        switch status {
        case .installed:
            return .ready
        case .supported:
            return .needsDownload("iOS needs to download this language pair. iOS offers the download when you translate in the LingoKey app.")
        case .unsupported:
            return .unavailable("Apple Translation does not support this language pair on this device.")
        @unknown default:
            return .unavailable("Apple Translation reported an unrecognized availability status.")
        }
        #endif
    }

    public func capabilities(for pair: LanguagePair) async -> EngineCapabilities {
        let supported = Set(TranslationLanguage.catalog.compactMap { $0.appleLanguageIdentifier == nil ? nil : $0.id })
        return EngineCapabilities(
            sourceLanguageIDs: supported,
            targetLanguageIDs: supported,
            supportedStyles: [.natural],
            quality: .general,
            requiresDownload: true,
            isKeyboardUsable: false,
            notes: "Real availability for each pair is checked with LanguageAvailability. Translation runs through the host app's translationTask session."
        )
    }

    /// Translation is driven by `SystemTranslationCoordinator`, not this
    /// method. Calling it directly produces an explicit error instead of a
    /// fabricated result.
    public func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput {
        throw TranslationError.systemSessionRequired
    }

    public func cancelAll() async {}
}
