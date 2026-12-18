import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class TranslationLibraryTests: XCTestCase {
    private func makeResult(source: String = "Hello", translated: String = "مرحبا") -> TranslationResult {
        TranslationResult(
            requestID: UUID(),
            sourceText: source,
            translatedText: translated,
            sourceLanguageID: "en",
            targetLanguageID: "ar",
            style: .natural,
            engineID: "offline.phrasebook",
            engineName: "Offline Phrasebook",
            quality: .phrasebookOnly,
            notices: [.phrasebookLimited],
            durationMilliseconds: 1.2
        )
    }

    func testHistoryIsNotStoredUnlessEnabled() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let url = dir.appendingPathComponent("library.json")
        let library = TranslationLibrary(fileURL: url)

        let skipped = library.recordHistory(from: makeResult(), historyEnabled: false)
        library.flush()

        XCTAssertNil(skipped)
        XCTAssertTrue(library.history().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "History off must not create a data file")

        let stored = library.recordHistory(from: makeResult(), historyEnabled: true)
        library.flush()
        XCTAssertNotNil(stored)
        XCTAssertEqual(library.history().count, 1)
        XCTAssertTrue(library.history().first?.fromHistory ?? false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testHistoryPersistsAcrossReloadsAndRespectsLimit() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let url = dir.appendingPathComponent("library.json")
        let library = TranslationLibrary(fileURL: url, historyLimit: 3)
        for index in 0..<5 {
            library.recordHistory(from: makeResult(source: "s\(index)", translated: "t\(index)"), historyEnabled: true)
        }
        library.flush()

        XCTAssertEqual(library.history().count, 3)
        XCTAssertEqual(library.history().map(\.sourceText), ["s4", "s3", "s2"])

        let reloaded = TranslationLibrary(fileURL: url, historyLimit: 3)
        XCTAssertEqual(reloaded.history().map(\.sourceText), ["s4", "s3", "s2"])
    }

    func testRemoveAndClearHistory() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let library = TranslationLibrary(fileURL: dir.appendingPathComponent("library.json"))
        let first = library.recordHistory(from: makeResult(source: "one"), historyEnabled: true)!
        let second = library.recordHistory(from: makeResult(source: "two"), historyEnabled: true)!
        XCTAssertEqual(library.history().count, 2)

        library.removeHistory(id: first.id)
        XCTAssertEqual(library.history().map(\.id), [second.id])

        library.clearHistory()
        library.flush()
        XCTAssertTrue(library.history().isEmpty)
        XCTAssertTrue(TranslationLibrary(fileURL: dir.appendingPathComponent("library.json")).history().isEmpty)
    }

    func testFavoritesAreExplicitDeduplicatedAndRemovable() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let url = dir.appendingPathComponent("library.json")
        let library = TranslationLibrary(fileURL: url)
        let result = makeResult()

        XCTAssertFalse(library.isFavorite(result))
        let favorite = library.addFavorite(from: result)
        XCTAssertTrue(library.isFavorite(result))
        library.addFavorite(from: result)
        XCTAssertEqual(library.favorites().count, 1, "Identical favorites must not duplicate")

        let other = library.addFavorite(from: makeResult(source: "Goodbye", translated: "مع السلامة"))
        XCTAssertEqual(library.favorites().count, 2)
        XCTAssertEqual(library.favorites().first?.id, other.id)
        XCTAssertFalse(library.favorites().contains { $0.id == favorite.id && $0.fromHistory })

        library.removeFavorite(id: other.id)
        XCTAssertEqual(library.favorites().map(\.id), [favorite.id])
        library.flush()
        XCTAssertEqual(TranslationLibrary(fileURL: url).favorites().map(\.id), [favorite.id])

        library.deleteAllFavorites()
        library.flush()
        XCTAssertTrue(library.favorites().isEmpty)
        XCTAssertTrue(TranslationLibrary(fileURL: url).favorites().isEmpty)
    }

    func testDeleteAllDataClearsHistoryAndFavorites() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let url = dir.appendingPathComponent("library.json")
        let library = TranslationLibrary(fileURL: url)
        let result = makeResult()
        library.recordHistory(from: result, historyEnabled: true)
        library.addFavorite(from: result)
        library.deleteAllData()
        library.flush()

        XCTAssertTrue(library.history().isEmpty)
        XCTAssertTrue(library.favorites().isEmpty)
        let reloaded = TranslationLibrary(fileURL: url)
        XCTAssertTrue(reloaded.history().isEmpty)
        XCTAssertTrue(reloaded.favorites().isEmpty)
    }

    func testFavoritesWorkEvenWhenHistoryIsDisabled() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let library = TranslationLibrary(fileURL: dir.appendingPathComponent("library.json"))
        library.recordHistory(from: makeResult(), historyEnabled: false)
        library.addFavorite(from: makeResult())
        XCTAssertTrue(library.history().isEmpty)
        XCTAssertEqual(library.favorites().count, 1)
    }

    func testCorruptLibraryFileStartsEmpty() throws {
        let dir = try TestSupport.makeTemporaryDirectory()
        let url = dir.appendingPathComponent("library.json")
        try Data("not-json".utf8).write(to: url)
        let library = TranslationLibrary(fileURL: url)
        XCTAssertTrue(library.history().isEmpty)
        XCTAssertTrue(library.favorites().isEmpty)
        XCTAssertNotNil(library.recordHistory(from: makeResult(), historyEnabled: true))
    }
}
