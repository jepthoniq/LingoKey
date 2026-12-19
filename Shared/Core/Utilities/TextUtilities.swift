import Foundation



public enum TextUtilities {
    
    
    public static func dominantDirection(of text: String) -> TextDirection {
        var rtl = 0
        var ltr = 0
        for scalar in text.unicodeScalars {
            if isStrongRTL(scalar) {
                rtl += 1
            } else if isStrongLTR(scalar) {
                ltr += 1
            }
        }
        return rtl > ltr ? .rtl : .ltr
    }

    public static func containsArabicScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x0600...0x06FF).contains(scalar.value)
                || (0x0750...0x077F).contains(scalar.value)
                || (0x08A0...0x08FF).contains(scalar.value)
                || (0xFB50...0xFDFF).contains(scalar.value)
                || (0xFE70...0xFEFF).contains(scalar.value)
        }
    }

    public static func isStrongRTL(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (0x0590...0x05FF).contains(v)       
            || (0x0600...0x06FF).contains(v)       
            || (0x0750...0x077F).contains(v)
            || (0x08A0...0x08FF).contains(v)
            || (0xFB1D...0xFDFF).contains(v)
            || (0xFE70...0xFEFF).contains(v)
    }

    public static func isStrongLTR(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) { return true }
        if (0x00C0...0x02AF).contains(v) { return true }
        if (0x0370...0x052F).contains(v) { return true }
        if (0x0900...0x097F).contains(v) { return true } 
        if (0x3040...0x30FF).contains(v) { return true } 
        if (0x4E00...0x9FFF).contains(v) { return true } 
        if (0xAC00...0xD7AF).contains(v) { return true } 
        return false
    }

    

    
    
    public static func normalizedForLookup(_ text: String) -> String {
        let compatibility = text.precomposedStringWithCompatibilityMapping
        var scalars = String.UnicodeScalarView()
        for scalar in compatibility.unicodeScalars {
            
            if (0x064B...0x065F).contains(scalar.value) { continue }
            if scalar.value == 0x0670 || scalar.value == 0x0640 { continue }
            scalars.append(scalar)
        }
        var result = String(scalars).lowercased()
        
        result = result.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines).union(.symbols))
        
        result = result.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return result
    }

    
    public static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    
    public static func suffix(_ text: String, maxLength: Int) -> String {
        guard maxLength > 0 else { return "" }
        guard text.count > maxLength else { return text }
        return String(text.suffix(maxLength))
    }
}



public enum KeyboardTextExtractor {
    
    
    
    public static func extractSource(beforeContext context: String?, maxLength: Int = TranslationLimits.maxKeyboardContextCharacters) -> String? {
        guard let context else { return nil }
        let trimmed = context.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, containsLetter(trimmed) else { return nil }
        let suffix = TextUtilities.suffix(trimmed, maxLength: maxLength)
        return suffix.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func containsLetter(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }

    
    
    public static func canReplaceSource(_ source: String) -> Bool {
        source.count <= TranslationLimits.maxReplaceCharacters
    }

    
    
    
    
    
    public static func replacementDeleteCount(beforeContext context: String?, source: String) -> Int? {
        guard let context, !source.isEmpty else { return nil }
        let contentEnd = context.lastIndex { !$0.isWhitespace }.map { context.index(after: $0) }
            ?? context.startIndex
        let trailingWhitespace = context.distance(from: contentEnd, to: context.endIndex)
        let content = String(context[..<contentEnd])
        guard content.hasSuffix(source) else { return nil }
        return source.count + trailingWhitespace
    }

    
    public static func shouldAutoCapitalize(context: String?) -> Bool {
        guard let context else { return true }
        if context.hasSuffix("\n") { return true }
        let trimmed = context.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.last else { return true }
        return ".!?".contains(last)
    }
}



public enum ClipboardSuggestionDecision: Equatable, Sendable {
    case suggest(detectedLanguageID: String)
    case ignore(ClipboardIgnoreReason)
}

public enum ClipboardIgnoreReason: String, Equatable, Sendable {
    case empty
    case tooShort
    case tooLong
    case noLetters
    case looksLikeURL
    case duplicate
    case sameAsTarget
    case detectionUncertain
    case pairUnsupported
}

public struct ClipboardSuggestionPolicy: Sendable {
    public let maxCharacters: Int
    public let minimumCharacters: Int

    public init(maxCharacters: Int = TranslationLimits.maxAutomaticClipboardCharacters, minimumCharacters: Int = 2) {
        self.maxCharacters = maxCharacters
        self.minimumCharacters = minimumCharacters
    }

    
    
    
    public func evaluate(
        text: String,
        targetLanguageID: String,
        detectedLanguageID: String?,
        isPairSupported: Bool,
        fingerprint: String,
        lastHandledFingerprint: String?
    ) -> ClipboardSuggestionDecision {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .ignore(.empty) }
        if trimmed.count < minimumCharacters { return .ignore(.tooShort) }
        if trimmed.count > maxCharacters { return .ignore(.tooLong) }
        if trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) && $0 != "\n" && $0 != "\t" }) {
            return .ignore(.noLetters)
        }
        if !KeyboardTextExtractor.containsLetter(trimmed) { return .ignore(.noLetters) }
        if looksLikeURL(trimmed) { return .ignore(.looksLikeURL) }
        if let lastHandledFingerprint, lastHandledFingerprint == fingerprint {
            return .ignore(.duplicate)
        }
        guard let detectedLanguageID else { return .ignore(.detectionUncertain) }
        if detectedLanguageID == targetLanguageID { return .ignore(.sameAsTarget) }
        if !isPairSupported { return .ignore(.pairUnsupported) }
        return .suggest(detectedLanguageID: detectedLanguageID)
    }

    public func looksLikeURL(_ text: String) -> Bool {
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.") { return true }
        if lower.contains("://"), !lower.contains(" ") { return true }
        
        if !lower.contains(" "), lower.contains("@"), lower.contains(".") { return true }
        return false
    }
}






public enum LocalFingerprint {
    public static func fingerprint(_ text: String, salt: String = "lingokey.clipboard.v1") -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in (salt + "\u{1F}" + text).utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}



public enum ShiftState: Equatable, Sendable {
    case off
    case oneShot
    case locked
}


public struct ShiftStateMachine: Equatable, Sendable {
    public private(set) var state: ShiftState = .off
    private var lastTapTime: TimeInterval?
    public let doubleTapInterval: TimeInterval

    public init(doubleTapInterval: TimeInterval = 0.4) {
        self.doubleTapInterval = doubleTapInterval
    }

    public var isUppercase: Bool { state != .off }

    @discardableResult
    public mutating func tapShift(at time: TimeInterval) -> ShiftState {
        switch state {
        case .off:
            state = .oneShot
            lastTapTime = time
        case .oneShot:
            if let lastTapTime, time - lastTapTime <= doubleTapInterval {
                state = .locked
            } else {
                state = .off
            }
            lastTapTime = nil
        case .locked:
            state = .off
            lastTapTime = nil
        }
        return state
    }

    
    public mutating func consumeLetter() {
        if state == .oneShot {
            state = .off
            lastTapTime = nil
        }
    }

    public mutating func reset() {
        state = .off
        lastTapTime = nil
    }
}
