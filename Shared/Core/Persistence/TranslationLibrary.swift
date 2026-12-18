import Foundation

/// Local, user-clearable history and favorites. Writes happen on a private
/// utility queue so neither the keyboard main thread nor SwiftUI rendering
/// waits on disk I/O.
public final class TranslationLibrary: @unchecked Sendable {
    private let fileURL: URL
    private let historyLimit: Int
    private let ioQueue = DispatchQueue(label: "com.lingokey.library.io", qos: .utility)
    private let stateLock = NSLock()
    private var snapshot: LibrarySnapshot

    public struct LibrarySnapshot: Codable, Equatable, Sendable {
        public var history: [SavedTranslation]
        public var favorites: [SavedTranslation]

        public init(history: [SavedTranslation] = [], favorites: [SavedTranslation] = []) {
            self.history = history
            self.favorites = favorites
        }
    }

    public init(fileURL: URL, historyLimit: Int = TranslationLimits.historyLimit) {
        self.fileURL = fileURL
        self.historyLimit = historyLimit
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) {
            self.snapshot = LibrarySnapshot(
                history: Array(decoded.history.prefix(historyLimit)),
                favorites: decoded.favorites
            )
        } else {
            self.snapshot = LibrarySnapshot()
        }
    }

    // MARK: Reads

    public func history() -> [SavedTranslation] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return snapshot.history
    }

    public func favorites() -> [SavedTranslation] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return snapshot.favorites
    }

    // MARK: History (opt-in)

    /// Records a translation only when the user has enabled history. Returns
    /// the stored entry, or `nil` when history is disabled.
    @discardableResult
    public func recordHistory(from result: TranslationResult, historyEnabled: Bool, now: Date = Date()) -> SavedTranslation? {
        guard historyEnabled else { return nil }
        let entry = SavedTranslation(result: result, fromHistory: true, createdAt: now)
        mutate { snapshot in
            snapshot.history.insert(entry, at: 0)
            if snapshot.history.count > historyLimit {
                snapshot.history = Array(snapshot.history.prefix(historyLimit))
            }
        }
        return entry
    }

    public func removeHistory(id: UUID) {
        mutate { snapshot in
            snapshot.history.removeAll { $0.id == id }
        }
    }

    public func clearHistory() {
        mutate { snapshot in
            snapshot.history.removeAll()
        }
    }

    // MARK: Favorites (explicit user action)

    @discardableResult
    public func addFavorite(from result: TranslationResult, now: Date = Date()) -> SavedTranslation {
        let favorite = SavedTranslation(result: result, fromHistory: false, createdAt: now)
        addFavorite(favorite)
        return favorite
    }

    public func addFavorite(_ favorite: SavedTranslation) {
        mutate { snapshot in
            let normalized = SavedTranslation(
                id: favorite.id,
                sourceText: favorite.sourceText,
                translatedText: favorite.translatedText,
                sourceLanguageID: favorite.sourceLanguageID,
                targetLanguageID: favorite.targetLanguageID,
                style: favorite.style,
                engineName: favorite.engineName,
                quality: favorite.quality,
                createdAt: favorite.createdAt,
                fromHistory: false
            )
            let duplicate = snapshot.favorites.contains { existing in
                existing.sourceText == normalized.sourceText
                    && existing.translatedText == normalized.translatedText
                    && existing.sourceLanguageID == normalized.sourceLanguageID
                    && existing.targetLanguageID == normalized.targetLanguageID
                    && existing.style == normalized.style
            }
            guard !duplicate else { return }
            snapshot.favorites.insert(normalized, at: 0)
        }
    }

    public func isFavorite(_ result: TranslationResult) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return snapshot.favorites.contains { existing in
            existing.sourceText == result.sourceText
                && existing.translatedText == result.translatedText
                && existing.sourceLanguageID == result.sourceLanguageID
                && existing.targetLanguageID == result.targetLanguageID
                && existing.style == result.style
        }
    }

    public func removeFavorite(id: UUID) {
        mutate { snapshot in
            snapshot.favorites.removeAll { $0.id == id }
        }
    }

    public func deleteAllFavorites() {
        mutate { snapshot in
            snapshot.favorites.removeAll()
        }
    }

    /// Clears both history and favorites and writes the empty state to disk.
    public func deleteAllData() {
        mutate { snapshot in
            snapshot.history.removeAll()
            snapshot.favorites.removeAll()
        }
    }

    // MARK: Persistence

    /// Waits for queued writes to finish. Intended for tests and controlled
    /// shutdown paths; never call from the I/O queue.
    public func flush() {
        ioQueue.sync {}
    }

    private func mutate(_ change: (inout LibrarySnapshot) -> Void) {
        stateLock.lock()
        change(&snapshot)
        let copy = snapshot
        stateLock.unlock()
        let url = fileURL
        ioQueue.async {
            Self.write(copy, to: url)
        }
    }

    private static func write(_ snapshot: LibrarySnapshot, to url: URL) {
        do {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(snapshot)
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: [.atomic])
            #endif
        } catch {
            // Deliberately silent: never log translation content or file paths
            // that could reveal user data. The in-memory state stays usable.
        }
    }
}
