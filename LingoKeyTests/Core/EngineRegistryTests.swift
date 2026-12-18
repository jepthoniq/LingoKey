import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class EngineRegistryTests: XCTestCase {
    private let pair = LanguagePair(sourceID: "en", targetID: "ar")

    private func generalCaps(styles: Set<TranslationStyle> = [.natural]) -> EngineCapabilities {
        TestSupport.makeCapabilities(styles: styles, quality: .general, requiresDownload: false)
    }

    func testInstalledGeneralEngineBeatsPhrasebook() async {
        let general = MockEngine(id: "general", displayName: "General", kind: .system,
                                 capabilities: generalCaps(), availability: .ready)
        let phrasebook = MockEngine(id: "phrasebook", displayName: "Phrasebook", kind: .phrasebook)
        let registry = EngineRegistry(engines: [phrasebook, general])
        let selected = await registry.selectRoute(for: pair)
        XCTAssertEqual(selected?.engineID, "general")
    }

    func testDownloadableGeneralEngineOutranksReadyPhrasebook() async {
        // In the host app, a general engine that needs the system download
        // prompt is still preferable to a limited phrasebook for free text.
        let general = MockEngine(id: "general", displayName: "General", kind: .system,
                                 capabilities: generalCaps(), availability: .needsDownload("Language pack"))
        let phrasebook = MockEngine(id: "phrasebook", displayName: "Phrasebook", kind: .phrasebook)
        let registry = EngineRegistry(engines: [phrasebook, general])
        let selected = await registry.selectRoute(for: pair)
        XCTAssertEqual(selected?.engineID, "general")
    }

    func testUnavailableGeneralEngineFallsBackToPhrasebook() async {
        let general = MockEngine(id: "general", displayName: "General", kind: .system,
                                 capabilities: generalCaps(), availability: .unavailable("Simulator"))
        let phrasebook = MockEngine(id: "phrasebook", displayName: "Phrasebook", kind: .phrasebook)
        let registry = EngineRegistry(engines: [general, phrasebook])
        let routes = await registry.routes(for: pair)
        let generalRoute = routes.first { $0.engineID == "general" }
        XCTAssertEqual(generalRoute?.score, 0)
        let selected = await registry.selectRoute(for: pair)
        XCTAssertEqual(selected?.engineID, "phrasebook")
    }

    func testUnsupportedPairReturnsNoSelection() async {
        let phrasebook = MockEngine(id: "phrasebook", kind: .phrasebook, capabilities: TestSupport.makeCapabilities(
            sources: ["en", "ar"], targets: ["en", "ar"], quality: .phrasebookOnly
        ))
        let registry = EngineRegistry(engines: [phrasebook])
        let selected = await registry.selectRoute(for: LanguagePair(sourceID: "en", targetID: "fr"))
        XCTAssertNil(selected)
        let routes = await registry.routes(for: LanguagePair(sourceID: "en", targetID: "fr"))
        XCTAssertEqual(routes.first?.supportsPair, false)
        XCTAssertEqual(routes.first?.score, 0)
    }

    func testStyleFilteringSelectsCapableEngine() async {
        let phrasebook = MockEngine(id: "phrasebook", kind: .phrasebook)
        let formalEngine = MockEngine(id: "formal", kind: .system,
                                      capabilities: generalCaps(styles: [.natural, .formal, .literal]),
                                      availability: .ready)
        let registry = EngineRegistry(engines: [phrasebook, formalEngine])
        let selected = await registry.selectRoute(for: pair, style: .formal)
        XCTAssertEqual(selected?.engineID, "formal")
        let noSlang = await registry.selectRoute(for: pair, style: .slang)
        XCTAssertNil(noSlang)
    }

    func testPreferredEngineRestrictsRouting() async {
        let general = MockEngine(id: "general", kind: .system, capabilities: generalCaps(), availability: .ready)
        let phrasebook = MockEngine(id: "phrasebook", kind: .phrasebook)
        let registry = EngineRegistry(engines: [general, phrasebook])
        let selected = await registry.selectRoute(for: pair, preferredEngineID: "phrasebook")
        XCTAssertEqual(selected?.engineID, "phrasebook")
        let missing = await registry.selectRoute(for: pair, preferredEngineID: "does.not.exist")
        XCTAssertNil(missing)
    }

    func testScoreFavorsReadyOverUnavailable() {
        let caps = generalCaps()
        let ready = EngineRegistry.score(availability: .ready, capabilities: caps, supportsPair: true, supportsStyle: true)
        let needsDownload = EngineRegistry.score(availability: .needsDownload("x"), capabilities: caps, supportsPair: true, supportsStyle: true)
        let unavailable = EngineRegistry.score(availability: .unavailable("x"), capabilities: caps, supportsPair: true, supportsStyle: true)
        XCTAssertGreaterThan(ready, needsDownload)
        XCTAssertGreaterThan(needsDownload, 0)
        XCTAssertEqual(unavailable, 0)
    }
}
