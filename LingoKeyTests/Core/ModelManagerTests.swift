import Foundation
import XCTest
#if canImport(LingoKey)
@testable import LingoKey
#else
@testable import LingoKeyCore
#endif

final class ModelManagerTests: XCTestCase {
    private struct SimulatedFailure: Error, LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private final class MockDownloader: ModelDownloading, @unchecked Sendable {
        private let lock = NSLock()
        var chunks: Int = 4
        var chunkDelayNanoseconds: UInt64 = 5_000_000
        var failuresRemaining: Int = 0
        var payload = Data("pack-bytes".utf8)
        private var _progressValues: [Double] = []
        private var _startCount = 0
        private var _destinations: [URL] = []

        var progressValues: [Double] {
            lock.lock(); defer { lock.unlock() }; return _progressValues
        }
        var startCount: Int {
            lock.lock(); defer { lock.unlock() }; return _startCount
        }
        var destinations: [URL] {
            lock.lock(); defer { lock.unlock() }; return _destinations
        }

        func download(pack: ModelPack, destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
            let (chunkCount, delay) = lock.withLock { () -> (Int, UInt64) in
                _startCount += 1
                _destinations.append(destination)
                return (max(1, chunks), chunkDelayNanoseconds)
            }

            for index in 0..<chunkCount {
                try Task.checkCancellation()
                if delay > 0 {
                    try await Task.sleep(nanoseconds: delay)
                }
                let value = Double(index + 1) / Double(chunkCount)
                lock.withLock { _progressValues.append(value) }
                progress(value)
            }
            try Task.checkCancellation()

            let (shouldFail, data) = lock.withLock { () -> (Bool, Data) in
                let willFail = failuresRemaining > 0
                if willFail { failuresRemaining -= 1 }
                return (willFail, payload)
            }

            if shouldFail { throw SimulatedFailure(message: "Simulated network failure") }
            try data.write(to: destination)
        }
    }

    private func makePacks() -> [ModelPack] {
        [
            ModelPack(
                id: "offline.phrasebook", name: "Offline Phrasebook", detail: "Bundled exact phrases",
                sourceLanguageIDs: ["en", "ar", "ar-IQ"], targetLanguageIDs: ["en", "ar", "ar-IQ"],
                licenseName: "CC0-1.0", sourceURL: "https://example.invalid/phrasebook",
                byteSize: 500, isBundled: true
            ),
            ModelPack(
                id: "test.neural.en-ar", name: "Test Neural Pack", detail: "Mock downloadable pack",
                sourceLanguageIDs: ["en"], targetLanguageIDs: ["ar"],
                licenseName: "Test License", sourceURL: "https://example.invalid/pack",
                byteSize: 10, isBundled: false,
                downloadURL: URL(string: "https://example.invalid/pack.bin")
            ),
            ModelPack(
                id: "test.unavailable", name: "No Source Pack", detail: "No URL",
                sourceLanguageIDs: ["en"], targetLanguageIDs: ["fr"],
                licenseName: "Test License", sourceURL: nil,
                byteSize: nil, isBundled: false, downloadURL: nil
            )
        ]
    }

    private func makeManager(
        downloader: (any ModelDownloading)? = nil,
        root: URL,
        packs: [ModelPack]? = nil
    ) -> ModelManager {
        ModelManager(
            packs: packs ?? makePacks(),
            installedDirectory: root.appendingPathComponent("installed", isDirectory: true),
            stateFileURL: root.appendingPathComponent("state.json"),
            downloader: downloader
        )
    }

    func testInitialStatesAndBundledStorage() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let manager = makeManager(root: root)
        let bundled = await manager.state(for: "offline.phrasebook")
        let neural = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(bundled, .installed)
        XCTAssertEqual(neural, .notInstalled)
        let usage = await manager.storageUsageBytes()
        XCTAssertEqual(usage, 500)
        let ids = await manager.allPacks().map(\.id)
        XCTAssertEqual(ids, ["offline.phrasebook", "test.neural.en-ar", "test.unavailable"])
    }

    func testMissingDownloaderOrURLIsReportedHonestly() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let manager = makeManager(downloader: nil, root: root)
        do {
            try await manager.download(packID: "test.neural.en-ar")
            XCTFail("Expected noDownloadSource")
        } catch let error as ModelManagerError {
            XCTAssertEqual(error, .noDownloadSource)
        }
        let state = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(state, .notInstalled)

        let withDownloader = makeManager(downloader: MockDownloader(), root: root)
        do {
            try await withDownloader.download(packID: "test.unavailable")
            XCTFail("Expected noDownloadSource for pack without URL")
        } catch let error as ModelManagerError {
            XCTAssertEqual(error, .noDownloadSource)
        }
    }

    func testSuccessfulDownloadInstallPersistAndRemove() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let downloader = MockDownloader()
        let manager = makeManager(downloader: downloader, root: root)

        try await manager.download(packID: "test.neural.en-ar")
        let state = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(state, .installed)
        XCTAssertEqual(downloader.startCount, 1)
        XCTAssertFalse(downloader.progressValues.isEmpty)
        XCTAssertEqual(downloader.progressValues.last, 1.0)

        let installedURL = await manager.installedFileURL(for: "test.neural.en-ar")
        XCTAssertTrue(FileManager.default.fileExists(atPath: installedURL.path))
        let partialURL = installedURL.appendingPathExtension("partial")
        XCTAssertFalse(FileManager.default.fileExists(atPath: partialURL.path))
        let usage = await manager.storageUsageBytes()
        XCTAssertEqual(usage, 500 + Int64(Data("pack-bytes".utf8).count))

        // A fresh manager with no downloader must still see the installed pack.
        let reloaded = makeManager(downloader: nil, root: root)
        let reloadedState = await reloaded.state(for: "test.neural.en-ar")
        XCTAssertEqual(reloadedState, .installed)

        try await manager.remove(packID: "test.neural.en-ar")
        let removedState = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(removedState, .notInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: installedURL.path))
        let afterRemoval = await makeManager(root: root).state(for: "test.neural.en-ar")
        XCTAssertEqual(afterRemoval, .notInstalled)
    }

    func testFailedDownloadCanBeRetried() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let downloader = MockDownloader()
        downloader.failuresRemaining = 1
        let manager = makeManager(downloader: downloader, root: root)

        do {
            try await manager.download(packID: "test.neural.en-ar")
            XCTFail("Expected failure")
        } catch {
            // expected
        }
        let failedState = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(failedState, .failed("Simulated network failure"))
        let usageAfterFailure = await manager.storageUsageBytes()
        XCTAssertEqual(usageAfterFailure, 500)

        try await manager.retry(packID: "test.neural.en-ar")
        let installedState = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(installedState, .installed)
        XCTAssertEqual(downloader.startCount, 2)
    }

    func testCancellationDuringDownloadRestoresNotInstalled() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let downloader = MockDownloader()
        downloader.chunks = 20
        downloader.chunkDelayNanoseconds = 25_000_000
        let manager = makeManager(downloader: downloader, root: root)

        let task = Task { try await manager.download(packID: "test.neural.en-ar") }
        let started = await TestSupport.waitFor {
            if case .downloading = await manager.state(for: "test.neural.en-ar") { return true }
            return false
        }
        XCTAssertTrue(started)
        await manager.cancelDownload(packID: "test.neural.en-ar")

        do {
            try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        let state = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(state, .notInstalled)
        let installedURL = await manager.installedFileURL(for: "test.neural.en-ar")
        XCTAssertFalse(FileManager.default.fileExists(atPath: installedURL.path))
    }

    func testEmptyDownloadIsRejected() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let downloader = MockDownloader()
        downloader.payload = Data()
        let manager = makeManager(downloader: downloader, root: root)
        do {
            try await manager.download(packID: "test.neural.en-ar")
            XCTFail("Expected invalidDownload")
        } catch {
            // expected
        }
        let state = await manager.state(for: "test.neural.en-ar")
        XCTAssertEqual(state, .failed("The download could not be installed: The downloaded file is empty."))
    }

    func testBundledPackCannotBeRemovedOrDownloaded() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let manager = makeManager(downloader: MockDownloader(), root: root)
        do {
            try await manager.remove(packID: "offline.phrasebook")
            XCTFail("Expected bundledPackCannotBeRemoved")
        } catch let error as ModelManagerError {
            XCTAssertEqual(error, .bundledPackCannotBeRemoved)
        }
        do {
            try await manager.download(packID: "offline.phrasebook")
            XCTFail("Expected alreadyInstalled")
        } catch let error as ModelManagerError {
            XCTAssertEqual(error, .alreadyInstalled)
        }
        do {
            try await manager.download(packID: "does.not.exist")
            XCTFail("Expected unknownPack")
        } catch let error as ModelManagerError {
            XCTAssertEqual(error, .unknownPack("does.not.exist"))
        }
    }

    func testRemoveRequiresInstalledState() async throws {
        let root = try TestSupport.makeTemporaryDirectory()
        let manager = makeManager(downloader: MockDownloader(), root: root)
        do {
            try await manager.remove(packID: "test.neural.en-ar")
            XCTFail("Expected notInstalled")
        } catch let error as ModelManagerError {
            XCTAssertEqual(error, .notInstalled)
        }
    }
}
