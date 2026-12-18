import Foundation

public enum ModelManagerError: Error, Equatable, LocalizedError, Sendable {
    case unknownPack(String)
    case noDownloadSource
    case bundledPackCannotBeRemoved
    case alreadyInstalled
    case downloadInProgress
    case notInstalled
    case invalidDownload(String)

    public var errorDescription: String? {
        switch self {
        case .unknownPack(let id):
            return "Unknown model pack: \(id)."
        case .noDownloadSource:
            return "No download source is configured for this pack. LingoKey does not ship a model server."
        case .bundledPackCannotBeRemoved:
            return "This pack is bundled with the app and can't be removed."
        case .alreadyInstalled:
            return "This pack is already installed."
        case .downloadInProgress:
            return "This pack is already downloading."
        case .notInstalled:
            return "This pack isn't installed."
        case .invalidDownload(let reason):
            return "The download could not be installed: \(reason)"
        }
    }
}

public enum ModelPackState: Equatable, Sendable {
    case notInstalled
    case downloading(progress: Double)
    case installed
    case failed(String)
}

public struct ModelPack: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let sourceLanguageIDs: [String]
    public let targetLanguageIDs: [String]
    public let licenseName: String
    public let sourceURL: String?
    public let byteSize: Int64?
    public let isBundled: Bool
    public let downloadURL: URL?

    public init(
        id: String,
        name: String,
        detail: String,
        sourceLanguageIDs: [String],
        targetLanguageIDs: [String],
        licenseName: String,
        sourceURL: String?,
        byteSize: Int64?,
        isBundled: Bool,
        downloadURL: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.detail = detail
        self.sourceLanguageIDs = sourceLanguageIDs
        self.targetLanguageIDs = targetLanguageIDs
        self.licenseName = licenseName
        self.sourceURL = sourceURL
        self.byteSize = byteSize
        self.isBundled = isBundled
        self.downloadURL = downloadURL
    }
}

/// Injected transport for model packs. No production implementation downloads
/// anything today: LingoKey ships one bundled phrasebook and relies on iOS for
/// system translation resources. The protocol exists so a reviewed, licensed
/// pack can be added later without rewriting the manager.
public protocol ModelDownloading: Sendable {
    func download(pack: ModelPack, destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws
}

/// Manages pack installation state, persistence, storage usage, cancellation,
/// retry, and removal. All state changes are actor-isolated; downloads happen
/// outside the keyboard process and never block typing.
public actor ModelManager {
    private let packsByID: [String: ModelPack]
    private let packOrder: [String]
    private let installedDirectory: URL
    private let stateFileURL: URL?
    private let downloader: (any ModelDownloading)?

    private var states: [String: ModelPackState] = [:]
    private var downloadTasks: [String: Task<Void, Error>] = [:]
    private var installedManifest: Set<String>

    public init(
        packs: [ModelPack],
        installedDirectory: URL,
        stateFileURL: URL? = nil,
        downloader: (any ModelDownloading)? = nil
    ) {
        self.packsByID = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, $0) })
        self.packOrder = packs.map(\.id)
        self.installedDirectory = installedDirectory
        self.stateFileURL = stateFileURL
        self.downloader = downloader

        var manifest = Set<String>()
        if let stateFileURL,
           let data = try? Data(contentsOf: stateFileURL),
           let ids = try? JSONDecoder().decode([String].self, from: data) {
            manifest = Set(ids)
        }
        self.installedManifest = manifest

        for pack in packs {
            if pack.isBundled {
                self.states[pack.id] = .installed
            } else if manifest.contains(pack.id),
                      FileManager.default.fileExists(atPath: installedDirectory.appendingPathComponent("\(pack.id).pack").path) {
                self.states[pack.id] = .installed
            } else {
                self.states[pack.id] = .notInstalled
            }
        }
    }

    // MARK: Queries

    public func allPacks() -> [ModelPack] {
        packOrder.compactMap { packsByID[$0] }
    }

    public func state(for packID: String) -> ModelPackState {
        states[packID] ?? .notInstalled
    }

    public func allStates() -> [String: ModelPackState] {
        states
    }

    public func installedFileURL(for packID: String) -> URL {
        installedDirectory.appendingPathComponent("\(packID).pack")
    }

    /// Real on-disk storage for installed packs. Bundled packs use their
    /// measured resource size; downloaded packs use their file size.
    public func storageUsageBytes() -> Int64 {
        var total: Int64 = 0
        for (packID, state) in states {
            guard state == .installed, let pack = packsByID[packID] else { continue }
            if pack.isBundled {
                total += pack.byteSize ?? 0
            } else {
                let path = installedFileURL(for: packID).path
                if let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                   let size = attributes[.size] as? NSNumber {
                    total += size.int64Value
                } else {
                    total += pack.byteSize ?? 0
                }
            }
        }
        return total
    }

    // MARK: Download lifecycle

    /// Starts a download and awaits its completion. Progress is reported via
    /// the closure and via `state(for:)`. Call `cancelDownload(packID:)` from
    /// another task to stop it.
    public func download(packID: String, progress: (@Sendable (Double) -> Void)? = nil) async throws {
        guard let pack = packsByID[packID] else { throw ModelManagerError.unknownPack(packID) }
        if pack.isBundled { throw ModelManagerError.alreadyInstalled }
        if states[packID] == .installed { throw ModelManagerError.alreadyInstalled }
        if case .downloading = states[packID] { throw ModelManagerError.downloadInProgress }
        guard let downloader, pack.downloadURL != nil else {
            throw ModelManagerError.noDownloadSource
        }

        states[packID] = .downloading(progress: 0)
        let task = Task<Void, Error> {
            try await self.performDownload(pack: pack, downloader: downloader, progress: progress)
        }
        downloadTasks[packID] = task

        do {
            try await task.value
            downloadTasks[packID] = nil
        } catch {
            downloadTasks[packID] = nil
            if error is CancellationError {
                states[packID] = .notInstalled
                throw CancellationError()
            }
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            states[packID] = .failed(message)
            throw error
        }
    }

    public func retry(packID: String, progress: (@Sendable (Double) -> Void)? = nil) async throws {
        guard let pack = packsByID[packID] else { throw ModelManagerError.unknownPack(packID) }
        if pack.isBundled { throw ModelManagerError.alreadyInstalled }
        if states[packID] == .installed { throw ModelManagerError.alreadyInstalled }
        states[packID] = .notInstalled
        try await download(packID: packID, progress: progress)
    }

    public func cancelDownload(packID: String) {
        downloadTasks[packID]?.cancel()
        downloadTasks[packID] = nil
        if states[packID] == .installed { return }
        states[packID] = .notInstalled
    }

    public func remove(packID: String) throws {
        guard let pack = packsByID[packID] else { throw ModelManagerError.unknownPack(packID) }
        if pack.isBundled { throw ModelManagerError.bundledPackCannotBeRemoved }
        guard states[packID] == .installed else { throw ModelManagerError.notInstalled }
        let url = installedFileURL(for: packID)
        try? FileManager.default.removeItem(at: url)
        installedManifest.remove(packID)
        persistManifest()
        states[packID] = .notInstalled
    }

    // MARK: Internals

    private func performDownload(
        pack: ModelPack,
        downloader: any ModelDownloading,
        progress: (@Sendable (Double) -> Void)?
    ) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: installedDirectory, withIntermediateDirectories: true)
        let destination = installedFileURL(for: pack.id)
        let partial = destination.appendingPathExtension("partial")
        try? fileManager.removeItem(at: partial)

        let progressHandler: @Sendable (Double) -> Void = { [weak self] value in
            let clamped = min(max(value, 0), 1)
            progress?(clamped)
            Task { await self?.updateProgress(packID: pack.id, value: clamped) }
        }

        do {
            try await downloader.download(pack: pack, destination: partial, progress: progressHandler)
            try Task.checkCancellation()
            let attributes = try fileManager.attributesOfItem(atPath: partial.path)
            let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            guard size > 0 else {
                throw ModelManagerError.invalidDownload("The downloaded file is empty.")
            }
            try? fileManager.removeItem(at: destination)
            try fileManager.moveItem(at: partial, to: destination)
            installedManifest.insert(pack.id)
            persistManifest()
            states[pack.id] = .installed
        } catch {
            try? fileManager.removeItem(at: partial)
            throw error
        }
    }

    private func updateProgress(packID: String, value: Double) {
        if case .downloading = states[packID] {
            states[packID] = .downloading(progress: value)
        }
    }

    private func persistManifest() {
        guard let stateFileURL else { return }
        do {
            try FileManager.default.createDirectory(at: stateFileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(installedManifest.sorted())
            try data.write(to: stateFileURL, options: [.atomic])
        } catch {
            // State remains correct in memory; the manifest retries on next change.
        }
    }
}
