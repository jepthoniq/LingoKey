import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// General-purpose translation through Google's public web endpoint.
///
/// This uses the keyless `translate_a/single` endpoint (the one the Google
/// Translate web widget uses), not the paid Cloud Translation API. It is
/// therefore labeled as unofficial: Google can change or block it at any time,
/// and text leaves the device. The engine never fabricates a result: network
/// and parsing failures become explicit errors.
public final class GoogleTranslationEngine: TranslationEngine, @unchecked Sendable {
    public static let engineID = "google.translate"

    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public let id: String
    public let displayName: String
    public let kind: EngineKind = .webService
    public let isOffline: Bool = false
    public let engineDescription: String

    private let transport: Transport
    private let endpoint = URL(string: "https://translate.googleapis.com/translate_a/single")!

    public init(
        id: String = GoogleTranslationEngine.engineID,
        displayName: String = "ترجمة Google",
        engineDescription: String = "ترجمة عامة عبر واجهة Google العامة غير الرسمية. ترسل النص إلى Google وتحتاج اتصالًا بالشبكة؛ قد تتوقف الواجهة دون إشعار. لا تُستخدم في لوحة المفاتيح دون الوصول الكامل.",
        transport: @escaping Transport = { request in
            try await URLSession.shared.data(for: request)
        }
    ) {
        self.id = id
        self.displayName = displayName
        self.engineDescription = engineDescription
        self.transport = transport
    }

    // MARK: TranslationEngine

    public func availability() async -> EngineAvailability {
        // Reachability is only knowable when a request runs; a network error
        // is surfaced explicitly by `translate`.
        .ready
    }

    public func capabilities(for pair: LanguagePair) async -> EngineCapabilities {
        let supported = Set(
            TranslationLanguage.catalog
                .filter { Self.googleCode(for: $0.id) != nil }
                .map(\.id)
        )
        return EngineCapabilities(
            sourceLanguageIDs: supported,
            targetLanguageIDs: supported,
            supportedStyles: [.natural],
            quality: .general,
            requiresDownload: false,
            isKeyboardUsable: true,
            notes: "واجهة Google العامة غير الرسمية: تحتاج شبكة، والجودة والدعم يختلفان حسب الزوج. النص يُرسل إلى Google."
        )
    }

    public func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput {
        guard request.style == .natural else {
            throw TranslationError.styleUnsupported(style: request.style, engineName: displayName)
        }
        let text = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw TranslationError.emptyText }

        guard let sourceCode = Self.googleCode(for: request.sourceLanguageID),
              let targetCode = Self.googleCode(for: request.targetLanguageID) else {
            throw TranslationError.unsupportedLanguagePair(
                sourceID: request.sourceLanguageID,
                targetID: request.targetLanguageID
            )
        }
        guard sourceCode != targetCode else { throw TranslationError.sameLanguage }

        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: sourceCode),
            URLQueryItem(name: "tl", value: targetCode),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]
        guard let url = components.url else {
            throw TranslationError.engineFailed("تعذّر تكوين طلب Google.")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.timeoutInterval = 15

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transportWithRateLimitRetry(urlRequest)
        } catch is CancellationError {
            throw TranslationError.cancelled
        } catch {
            throw TranslationError.engineFailed(
                "تعذّر الاتصال بـ Google. تحقق من الشبكة (وفي لوحة المفاتيح من الوصول الكامل). \(error.localizedDescription)"
            )
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            if http.statusCode == 429 {
                throw TranslationError.engineFailed(
                    "تم تقييد طلبات Google مؤقتًا (HTTP 429). انتظر قليلًا ثم أعد المحاولة، أو اختر محرك ترجمة آخر من الإعدادات."
                )
            }
            throw TranslationError.engineFailed("أعادت Google حالة HTTP \(http.statusCode).")
        }
        guard let translated = Self.parseTranslation(data), !translated.isEmpty else {
            throw TranslationError.engineFailed("تعذّر قراءة رد Google. قد تكون الواجهة العامة تغيّرت.")
        }
        return EngineTranslationOutput(text: translated)
    }

    public func cancelAll() async {}

    // MARK: Helpers

    /// One retry after a short pause when Google rate-limits (429). The second
    /// response is returned as-is so the caller can report the failure.
    private func transportWithRateLimitRetry(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let first = try await transport(request)
        if let http = first.1 as? HTTPURLResponse, http.statusCode == 429 {
            try await Task.sleep(nanoseconds: 500_000_000)
            return try await transport(request)
        }
        return first
    }

    /// Google expects its own language codes for a few catalog entries.
    /// Iraqi Arabic is intentionally excluded: Google does not offer a
    /// distinct Iraqi dialect, so the phrasebook remains its honest path.
    static func googleCode(for languageID: String) -> String? {
        if languageID == "ar-IQ" { return nil }
        switch languageID {
        case "zh-Hans": return "zh-CN"
        case "zh-Hant": return "zh-TW"
        default: return TranslationLanguage.language(for: languageID)?.bcp47 ?? languageID
        }
    }

    /// Extracts and joins the translated segments from Google's array reply:
    /// `[[["translated", "source", ...], ...], null, "en", ...]`.
    static func parseTranslation(_ data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = json.first as? [Any] else {
            return nil
        }
        var output = ""
        for case let segment as [Any] in segments {
            if let text = segment.first as? String {
                output += text
            }
        }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
