import XCTest
@testable import LingoKey

final class AppStorageLocationTests: XCTestCase {
    func testAppGroupIdentifierMatchesEntitlements() {
        // Must stay in sync with both entitlements files and SharedPreferences.
        XCTAssertEqual(AppStorageLocation.appGroupIdentifier, "group.com.lingokey.app")
    }

    func testDataFilesLiveInsideLingoKeyDataDirectory() {
        let dataDirectory = AppStorageLocation.dataDirectory()
        XCTAssertEqual(dataDirectory.lastPathComponent, "LingoKeyData")

        let libraryURL = AppStorageLocation.libraryFileURL()
        XCTAssertEqual(libraryURL.lastPathComponent, "translation-library.json")
        XCTAssertEqual(libraryURL.deletingLastPathComponent(), dataDirectory)

        let modelDirectory = AppStorageLocation.modelDirectory()
        XCTAssertEqual(modelDirectory.lastPathComponent, "ModelPacks")
        XCTAssertEqual(modelDirectory.deletingLastPathComponent(), dataDirectory)

        let modelStateURL = AppStorageLocation.modelStateFileURL()
        XCTAssertEqual(modelStateURL.lastPathComponent, "model-packs.json")
        XCTAssertEqual(modelStateURL.deletingLastPathComponent(), dataDirectory)
    }

    func testSharedContainerReportingMatchesLookup() {
        XCTAssertEqual(
            AppStorageLocation.isUsingSharedContainer(),
            AppStorageLocation.sharedContainerURL() != nil
        )
    }

    func testLibraryRoundTripsInHostAppStorage() throws {
        // The host app owns the shared container, so this exercises the real
        // persistence path without depending on a fixed file location.
        let directory = AppStorageLocation.dataDirectory()
            .appendingPathComponent("Tests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("library.json")
        let library = TranslationLibrary(fileURL: fileURL)
        let result = TranslationResult(
            requestID: UUID(),
            sourceText: "Good morning",
            translatedText: "صباح الخير",
            sourceLanguageID: "en",
            targetLanguageID: "ar",
            style: .natural,
            engineID: OfflinePhrasebookEngine.engineID,
            engineName: "Offline Phrasebook",
            quality: .phrasebookOnly,
            notices: [.phrasebookLimited],
            durationMilliseconds: 0.1
        )
        XCTAssertNotNil(library.recordHistory(from: result, historyEnabled: true))
        library.addFavorite(from: result)
        library.flush()

        let reloaded = TranslationLibrary(fileURL: fileURL)
        XCTAssertEqual(reloaded.history().count, 1)
        XCTAssertEqual(reloaded.favorites().count, 1)
        XCTAssertEqual(reloaded.history().first?.translatedText, "صباح الخير")
        XCTAssertTrue(reloaded.isFavorite(result))
    }
}
