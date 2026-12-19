import Foundation
import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class GoogleTranslationEngineTests: XCTestCase {
    private final class Box: @unchecked Sendable {
        var value: URL?
    }

    private func request(
        _ text: String = "Hello there",
        source: String = "en",
        target: String = "ar",
        style: TranslationStyle = .natural
    ) -> EngineTranslationRequest {
        EngineTranslationRequest(
            requestID: UUID(),
            text: text,
            sourceLanguageID: source,
            targetLanguageID: target,
            style: style
        )
    }

    private func engine(
        responding payload: String = #"[[["مرحبًا بك", "Hello there", null, null, 10]], null, "en"]"#,
        status: Int = 200,
        captured: Box? = nil
    ) -> GoogleTranslationEngine {
        GoogleTranslationEngine(transport: { request in
            captured?.value = request.url
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(payload.utf8), response)
        })
    }

    func testParsesTranslatedSegments() async throws {
        let output = try await engine().translate(request())
        XCTAssertEqual(output.text, "مرحبًا بك")
        XCTAssertTrue(output.notices.isEmpty)
    }

    func testBuildsEncodedGoogleRequest() async throws {
        let box = Box()
        _ = try await engine(captured: box).translate(request("Hello world & more", source: "en", target: "ar"))
        let components = URLComponents(url: box.value!, resolvingAgainstBaseURL: false)!
        XCTAssertEqual(components.host, "translate.googleapis.com")
        let items = components.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "q" }?.value, "Hello world & more")
        XCTAssertEqual(items.first { $0.name == "sl" }?.value, "en")
        XCTAssertEqual(items.first { $0.name == "tl" }?.value, "ar")
        XCTAssertEqual(items.first { $0.name == "dt" }?.value, "t")
    }

    func testHTTPFailureIsExplicit() async {
        do {
            _ = try await engine(status: 429).translate(request())
            XCTFail("Expected an explicit error")
        } catch let error as TranslationError {
            guard case .engineFailed(let message) = error else {
                return XCTFail("Unexpected error \(error)")
            }
            XCTAssertTrue(message.contains("429"))
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testUnsupportedStyleIsRejected() async {
        do {
            _ = try await engine().translate(request(style: .formal))
            XCTFail("Expected style rejection")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .styleUnsupported(style: .formal, engineName: "ترجمة Google"))
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testIraqiArabicIsNotClaimedByGoogle() async {
        let capabilities = await engine().capabilities(
            for: LanguagePair(sourceID: "en", targetID: "ar")
        )
        XCTAssertFalse(capabilities.sourceLanguageIDs.contains("ar-IQ"))
        XCTAssertFalse(capabilities.targetLanguageIDs.contains("ar-IQ"))
        XCTAssertEqual(capabilities.quality, .general)
        XCTAssertTrue(capabilities.isKeyboardUsable)
        XCTAssertEqual(capabilities.supportedStyles, [.natural])
    }
}

final class LingvaTranslationEngineTests: XCTestCase {
    private final class Box: @unchecked Sendable {
        var url: URL?
    }

    private func request(_ text: String = "Hello", source: String = "en", target: String = "ar") -> EngineTranslationRequest {
        EngineTranslationRequest(
            requestID: UUID(),
            text: text,
            sourceLanguageID: source,
            targetLanguageID: target,
            style: .natural
        )
    }

    func testParsesLingvaTranslationAndEncodesThePath() async throws {
        let box = Box()
        let engine = LingvaTranslationEngine(
            instance: URL(string: "https://lingva.example")!,
            transport: { request in
                box.url = request.url
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!
                return (Data(#"{"translation":"مرحبا بالعالم"}"#.utf8), response)
            }
        )
        let output = try await engine.translate(request("Hello world"))
        XCTAssertEqual(output.text, "مرحبا بالعالم")
        XCTAssertEqual(box.url?.path, "/api/v1/en/ar/Hello world")
        XCTAssertTrue(box.url?.absoluteString.contains("Hello%20world") == true)
    }

    func testLingvaHTTPFailureIsExplicit() async {
        let engine = LingvaTranslationEngine(
            instance: URL(string: "https://lingva.example")!,
            transport: { request in
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 429,
                    httpVersion: nil,
                    headerFields: nil
                )!
                return (Data(), response)
            }
        )
        do {
            _ = try await engine.translate(request())
            XCTFail("Expected an explicit error")
        } catch let error as TranslationError {
            guard case .engineFailed(let message) = error else {
                return XCTFail("Unexpected error \(error)")
            }
            XCTAssertTrue(message.contains("429"))
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }
}
