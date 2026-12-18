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
    public let displayName: String = "ترجمة Apple (النظام)"
    public let kind: EngineKind = .system
    public let isOffline: Bool = false
    public let engineDescription: String = "ترجمة عامة يوفّرها iOS 18+ داخل تطبيق LingoKey. يعتمد التوفر على زوج اللغات وتنزيلات اللغة التي يديرها iOS. غير متاحة في إضافة لوحة المفاتيح أو في محاكي iOS."

    public init() {}

    public func availability() async -> EngineAvailability {
        #if targetEnvironment(simulator)
        return .unavailable("إطار الترجمة من Apple لا يعمل في محاكي iOS. استخدم جهازًا فعليًا لاختبار ترجمة النظام.")
        #else
        return .ready
        #endif
    }

    public func availability(for pair: LanguagePair) async -> EngineAvailability {
        #if targetEnvironment(simulator)
        return .unavailable("إطار الترجمة من Apple لا يعمل في محاكي iOS. استخدم جهازًا فعليًا لاختبار ترجمة النظام.")
        #else
        guard let sourceIdentifier = TranslationLanguage.language(for: pair.sourceID)?.appleLanguageIdentifier,
              let targetIdentifier = TranslationLanguage.language(for: pair.targetID)?.appleLanguageIdentifier else {
            return .unavailable("ترجمة Apple لا تدعم إحدى هذه اللغات.")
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
            return .needsDownload("يحتاج iOS إلى تنزيل زوج اللغات هذا. سيعرض iOS التنزيل عند الترجمة في تطبيق LingoKey.")
        case .unsupported:
            return .unavailable("ترجمة Apple لا تدعم زوج اللغات هذا على هذا الجهاز.")
        @unknown default:
            return .unavailable("أبلغت ترجمة Apple عن حالة توفر غير معروفة.")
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
            notes: "يُتحقق من التوفر الفعلي لكل زوج عبر LanguageAvailability. تعمل الترجمة عبر جلسة translationTask في التطبيق المضيف."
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
