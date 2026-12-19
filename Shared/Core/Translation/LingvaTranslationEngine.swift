import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// General-purpose translation through a Lingva Translate instance.
///
/// Lingva is an open-source alternative front-end for Google Translate
/// (AGPL-3.0). Public instances expose a keyless REST API, so this is a free
/// fallback when Google's own public endpoint rate-limits. It is still a
/// network service: text leaves the device, instances may be rate-limited or
/// disappear, and the engine never fabricates a result.
public final class LingvaTranslationEngine: TranslationEngine, @unchecked Sendable {
    public static let engineID = "lingva.translate"

    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public let id: String
    public let displayName: String
    public let kind: EngineKind = .webService
    public let isOffline: Bool = false
    public let engineDescription: String

    private let instance: URL
    private let transport: Transport

    public init(
        id: String = LingvaTranslationEngine.engineID,
        displayName: String = "ترجمة Lingva",
        engineDescription: String = "ترجمة عامة عبر Lingva، واجهة مفتوحة المصدر لـGoogle Translate. مجانية بدون مفتاح، لكنها تعتمد على نسخة عامة قد تتوقف أو تُقيَّد. ترسل النص عبر الشبكة وتحتاج الوصول الكامل في لوحة المفاتيح.",
        instance: URL = URL(string: "https://lingva.ml")!,
        transport: @escaping Transport = { request in
            try await URLSession.shared.data(for: request)
        }
    ) {
        self.id = id
        self.displayName = displayName
        self.engineDescription = engineDescription
        self.instance = instance
        self.transport = transport
    }

    // MARK: TranslationEngine

    public func availability() async -> EngineAvailability {
        .ready
    }

    public func capabilities(for pair: LanguagePair) async -> EngineCapabilities {
        let supported = Set(
            TranslationLanguage.catalog
                .filter { GoogleTranslationEngine.googleCode(for: $0.id) != nil }
                .map(\.id)
        )
        return EngineCapabilities(
            sourceLanguageIDs: supported,
            targetLanguageIDs: supported,
            supportedStyles: [.natural],
            quality: .general,
            requiresDownload: false,
            isKeyboardUsable: true,
            notes: "نسخة Lingva عامة: تحتاج شبكة، وقد تختلف الجودة والدعم حسب الزوج. النص يُرسل إلى الخدمة."
        )
    }

    public func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput {
        guard request.style == .natural else {
            throw TranslationError.styleUnsupported(style: request.style, engineName: displayName)
        }
        let text = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw TranslationError.emptyText }
        guard let sourceCode = GoogleTranslationEngine.googleCode(for: request.sourceLanguageID),
              let targetCode = GoogleTranslationEngine.googleCode(for: request.targetLanguageID) else {
            throw TranslationError.unsupportedLanguagePair(
                sourceID: request.sourceLanguageID,
                targetID: request.targetLanguageID
            )
        }
        guard sourceCode != targetCode else { throw TranslationError.sameLanguage }

        let encodedText = text.addingPercentEncoding(
            withAllowedCharacters: CharacterSet.urlPathAllowed.subtracting(
                CharacterSet(charactersIn: "/?#%")
            )
        ) ?? text
        guard let url = URL(string: "\(instance.absoluteString)/api/v1/\(sourceCode)/\(targetCode)/\(encodedText)") else {
            throw TranslationError.engineFailed("تعذّر تكوين طلب Lingva.")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.timeoutInterval = 15

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(urlRequest)
        } catch {
            throw TranslationError.engineFailed(
                "تعذّر الاتصال بـ Lingva. تحقق من الشبكة. \(error.localizedDescription)"
            )
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw TranslationError.engineFailed("أعادت Lingva حالة HTTP \(http.statusCode).")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let translated = json["translation"] as? String,
              !translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.engineFailed("تعذّر قراءة رد Lingva. قد تكون النسخة العامة متوقفة.")
        }
        return EngineTranslationOutput(text: translated)
    }

    public func cancelAll() async {}
}
