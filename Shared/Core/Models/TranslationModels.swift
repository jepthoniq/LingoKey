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
            return "Enter some text to translate."
        case .textTooLong(let max):
            return "Text is longer than the \(max)-character limit for one translation."
        case .sameLanguage:
            return "The source and target languages are the same."
        case .languageNotDetected:
            return "Could not detect the language reliably. Choose the source language manually."
        case .unsupportedLanguagePair(let source, let target):
            return "No installed engine supports \(source) to \(target)."
        case .noEngineAvailable(let source, let target):
            return "No translation engine is currently available for \(source) to \(target). Check Models for engine status."
        case .noKeyboardEngine:
            return "Translation isn't available inside the keyboard. Open LingoKey to translate, or use the offline phrasebook for exact phrases."
        case .engineUnavailable(_, let reason):
            return reason
        case .styleUnsupported(let style, let engine):
            return "\(style.displayName) style isn't available from \(engine). Choose Natural style or switch engine."
        case .phraseNotFound:
            return "This phrase isn't in the offline phrasebook. The phrasebook only knows a small set of exact phrases."
        case .engineFailed(let message):
            return message
        case .cancelled:
            return "Translation was cancelled."
        case .stale:
            return "This translation was replaced by a newer request."
        case .timedOut:
            return "Translation took too long and was stopped."
        case .systemSessionRequired:
            return "This engine is driven by the in-app system translation session."
        case .systemTranslationUnavailable(let reason):
            return reason
        case .clipboardUnavailable:
            return "Clipboard access isn't available. Full Access may be required for clipboard features."
        case .downloadFailed(let message):
            return message
        }
    }
}

// MARK: - Display helpers shared by app and keyboard

public extension TranslationStyle {
    var displayName: String {
        switch self {
        case .natural: return "Natural"
        case .casual: return "Casual"
        case .formal: return "Formal"
        case .slang: return "Slang"
        case .literal: return "Literal"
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
