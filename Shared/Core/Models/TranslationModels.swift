import Foundation

// MARK: - Style

/// User-selectable tone. Engines declare which styles they can genuinely apply.
/// The UI must show an explicit "not available" state instead of pretending.
public enum TranslationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case natural
    case casual
    case formal
    case slang
    case literal

    public var id: String { rawValue }
}

// MARK: - Engine description types

public enum EngineKind: String, Codable, Sendable {
    case system
    case phrasebook
    case webService
    case neuralModel
}

public enum TranslationQuality: String, Codable, Sendable, Comparable {
    /// General-purpose translation (for example Apple's system translation).
    case general
    /// Exact curated phrases only. Never presented as general translation.
    case phrasebookOnly
    /// Experimental dialect coverage that has not been native-speaker validated.
    case experimental

    private var rank: Int {
        switch self {
        case .experimental: return 0
        case .phrasebookOnly: return 1
        case .general: return 2
        }
    }

    public static func < (lhs: TranslationQuality, rhs: TranslationQuality) -> Bool {
        lhs.rank < rhs.rank
    }
}

public enum EngineAvailability: Equatable, Sendable {
    case ready
    case needsDownload(String)
    case unavailable(String)

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

public struct EngineCapabilities: Equatable, Sendable {
    public let sourceLanguageIDs: Set<String>
    public let targetLanguageIDs: Set<String>
    public let supportedStyles: Set<TranslationStyle>
    public let quality: TranslationQuality
    public let requiresDownload: Bool
    /// Host-app-only engines (Apple Translation on iOS 18-25) are never
    /// registered in the keyboard extension.
    public let isKeyboardUsable: Bool
    public let notes: String

    public init(
        sourceLanguageIDs: Set<String>,
        targetLanguageIDs: Set<String>,
        supportedStyles: Set<TranslationStyle>,
        quality: TranslationQuality,
        requiresDownload: Bool,
        isKeyboardUsable: Bool,
        notes: String
    ) {
        self.sourceLanguageIDs = sourceLanguageIDs
        self.targetLanguageIDs = targetLanguageIDs
        self.supportedStyles = supportedStyles
        self.quality = quality
        self.requiresDownload = requiresDownload
        self.isKeyboardUsable = isKeyboardUsable
        self.notes = notes
    }

    public func supports(sourceID: String, targetID: String) -> Bool {
        sourceID != targetID
            && sourceLanguageIDs.contains(sourceID)
            && targetLanguageIDs.contains(targetID)
    }
}

public struct EngineRoute: Equatable, Sendable {
    public let engineID: String
    public let engineName: String
    public let kind: EngineKind
    public let availability: EngineAvailability
    public let capabilities: EngineCapabilities
    public let supportsPair: Bool
    public let supportsStyle: Bool
    public let score: Int
}

// MARK: - Request / result

/// Structured, localizable notices attached to a result. The UI turns these
/// into localized text; engines never inject unsourced marketing claims.
public enum TranslationNotice: String, Codable, Equatable, Sendable {
    case phrasebookLimited
    case iraqiExperimental
    case systemNeedsDownload
    case detectedApproximately
    case systemEngineOnDevice
    case fallbackEngine
}

public struct TranslationRequest: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let text: String
    /// `nil` asks the manager to detect the source language. Callers should
    /// only leave this `nil` when auto-detection is enabled for the workflow.
    public let sourceLanguageID: String?
    public let targetLanguageID: String
    public let style: TranslationStyle
    /// Optional explicit engine choice. `nil` lets the registry route.
    public let preferredEngineID: String?

    public init(
        id: UUID = UUID(),
        text: String,
        sourceLanguageID: String?,
        targetLanguageID: String,
        style: TranslationStyle = .natural,
        preferredEngineID: String? = nil
    ) {
        self.id = id
        self.text = text
        self.sourceLanguageID = sourceLanguageID
        self.targetLanguageID = targetLanguageID
        self.style = style
        self.preferredEngineID = preferredEngineID
    }
}

public struct EngineTranslationRequest: Equatable, Sendable {
    public let requestID: UUID
    public let text: String
    public let sourceLanguageID: String
    public let targetLanguageID: String
    public let style: TranslationStyle

    public init(requestID: UUID, text: String, sourceLanguageID: String, targetLanguageID: String, style: TranslationStyle) {
        self.requestID = requestID
        self.text = text
        self.sourceLanguageID = sourceLanguageID
        self.targetLanguageID = targetLanguageID
        self.style = style
    }
}

public struct EngineTranslationOutput: Equatable, Sendable {
    public let text: String
    public let notices: [TranslationNotice]

    public init(text: String, notices: [TranslationNotice] = []) {
        self.text = text
        self.notices = notices
    }
}

public struct TranslationResult: Equatable, Sendable {
    public let requestID: UUID
    public let sourceText: String
    public let translatedText: String
    public let sourceLanguageID: String
    public let targetLanguageID: String
    public let style: TranslationStyle
    public let engineID: String
    public let engineName: String
    public let quality: TranslationQuality
    public let notices: [TranslationNotice]
    public let durationMilliseconds: Double

    public init(
        requestID: UUID,
        sourceText: String,
        translatedText: String,
        sourceLanguageID: String,
        targetLanguageID: String,
        style: TranslationStyle,
        engineID: String,
        engineName: String,
        quality: TranslationQuality,
        notices: [TranslationNotice],
        durationMilliseconds: Double
    ) {
        self.requestID = requestID
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.sourceLanguageID = sourceLanguageID
        self.targetLanguageID = targetLanguageID
        self.style = style
        self.engineID = engineID
        self.engineName = engineName
        self.quality = quality
        self.notices = notices
        self.durationMilliseconds = durationMilliseconds
    }

    /// A limited result is never shown as if it were general translation.
    public var isLimited: Bool {
        quality != .general
    }
}

// MARK: - Detection

public struct LanguageDetectionResult: Equatable, Sendable {
    public let languageID: String
    public let confidence: Double
    /// True when the detected language is only a best-effort script guess.
    public let isApproximate: Bool

    public init(languageID: String, confidence: Double, isApproximate: Bool = false) {
        self.languageID = languageID
        self.confidence = confidence
        self.isApproximate = isApproximate
    }
}

public protocol LanguageDetector: Sendable {
    func detect(_ text: String) async -> LanguageDetectionResult?
}

// MARK: - Errors

public enum TranslationError: Error, Equatable, LocalizedError, Sendable {
    case emptyText
    case textTooLong(maxCharacters: Int)
    case sameLanguage
    case languageNotDetected
    case unsupportedLanguagePair(sourceID: String, targetID: String)
    case noEngineAvailable(sourceID: String, targetID: String)
    case noKeyboardEngine
    case engineUnavailable(engineID: String?, reason: String)
    case styleUnsupported(style: TranslationStyle, engineName: String)
    case phraseNotFound
    case engineFailed(String)
    case cancelled
    /// A newer request replaced this one; the result must not be displayed.
    case stale
    case timedOut
    case systemSessionRequired
    case systemTranslationUnavailable(String)
    case clipboardUnavailable
    case downloadFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyText:
            return "أدخل نصًا للترجمة."
        case .textTooLong(let max):
            return "النص أطول من الحد المسموح (\(max) حرفًا) لترجمة واحدة."
        case .sameLanguage:
            return "لغة المصدر ولغة الهدف متطابقتان."
        case .languageNotDetected:
            return "تعذّر تحديد اللغة بثقة. اختر لغة المصدر يدويًا."
        case .unsupportedLanguagePair(let source, let target):
            let sourceName = TranslationLanguage.language(for: source)?.arabicName ?? source
            let targetName = TranslationLanguage.language(for: target)?.arabicName ?? target
            return "لا يوجد محرك مثبّت يدعم الترجمة من \(sourceName) إلى \(targetName)."
        case .noEngineAvailable(let source, let target):
            let sourceName = TranslationLanguage.language(for: source)?.arabicName ?? source
            let targetName = TranslationLanguage.language(for: target)?.arabicName ?? target
            return "لا يتوفر محرك ترجمة حاليًا للترجمة من \(sourceName) إلى \(targetName). تحقق من شاشة النماذج لحالة المحركات."
        case .noKeyboardEngine:
            return "الترجمة غير متاحة داخل لوحة المفاتيح. افتح LingoKey للترجمة، أو استخدم كتاب العبارات دون اتصال للعبارات المحددة."
        case .engineUnavailable(_, let reason):
            return reason
        case .styleUnsupported(let style, let engine):
            return "نمط \(style.displayName) غير متاح من \(engine). اختر النمط «طبيعي» أو بدّل المحرك."
        case .phraseNotFound:
            return "هذه العبارة غير موجودة في كتاب العبارات دون اتصال. يحتوي كتاب العبارات على مجموعة صغيرة فقط من العبارات المحددة."
        case .engineFailed(let message):
            return message
        case .cancelled:
            return "أُلغيت الترجمة."
        case .stale:
            return "استُبدلت هذه الترجمة بطلب أحدث."
        case .timedOut:
            return "استغرقت الترجمة وقتًا طويلًا وتم إيقافها."
        case .systemSessionRequired:
            return "هذا المحرك يعمل عبر جلسة الترجمة النظامية داخل التطبيق."
        case .systemTranslationUnavailable(let reason):
            return reason
        case .clipboardUnavailable:
            return "الوصول إلى الحافظة غير متاح. قد يلزم تفعيل الوصول الكامل لميزات الحافظة."
        case .downloadFailed(let message):
            return message
        }
    }
}

// MARK: - Display helpers shared by app and keyboard

public extension TranslationStyle {
    var displayName: String {
        switch self {
        case .natural: return "طبيعي"
        case .casual: return "عامّي"
        case .formal: return "رسمي"
        case .slang: return "مصطلحات"
        case .literal: return "حرفي"
        }
    }
}

public struct TranslationLimits {
    public static let maxCharacters = 600
    public static let maxKeyboardContextCharacters = 500
    public static let maxReplaceCharacters = 120
    public static let maxAutomaticClipboardCharacters = 400
    public static let historyLimit = 200
}
