import Foundation

// MARK: - Dataset

public struct PhrasebookEntry: Codable, Equatable, Sendable {
    public let id: String
    /// Language identifier -> phrase text. Only languages present here exist in
    /// the entry; the engine never invents a missing translation.
    public let texts: [String: String]
    public let note: String?

    public init(id: String, texts: [String: String], note: String? = nil) {
        self.id = id
        self.texts = texts
        self.note = note
    }
}

public struct PhrasebookDataset: Codable, Equatable, Sendable {
    public let version: String
    public let license: String
    public let provenance: String
    public let reviewStatus: String
    public let notes: String
    public let entries: [PhrasebookEntry]

    public init(version: String, license: String, provenance: String, reviewStatus: String, notes: String, entries: [PhrasebookEntry]) {
        self.version = version
        self.license = license
        self.provenance = provenance
        self.reviewStatus = reviewStatus
        self.notes = notes
        self.entries = entries
    }

    public var languageIDs: Set<String> {
        var ids = Set<String>()
        for entry in entries {
            ids.formUnion(entry.texts.keys)
        }
        return ids
    }

    public static func decode(_ data: Data) throws -> PhrasebookDataset {
        do {
            let dataset = try JSONDecoder().decode(PhrasebookDataset.self, from: data)
            guard !dataset.entries.isEmpty else {
                throw PhrasebookError.invalidDataset("The dataset has no entries.")
            }
            for entry in dataset.entries {
                if entry.texts.isEmpty || entry.texts.values.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                    throw PhrasebookError.invalidDataset("Entry \(entry.id) has an empty translation.")
                }
            }
            return dataset
        } catch let error as PhrasebookError {
            throw error
        } catch {
            throw PhrasebookError.invalidDataset(error.localizedDescription)
        }
    }

    /// Loads the bundled JSON. Uses `Bundle.module` under SwiftPM (Linux core
    /// validation) and the enclosing app/extension bundle inside Xcode.
    public static func bundled() throws -> PhrasebookDataset {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: PhrasebookBundleToken.self)
        #endif
        guard let url = bundle.url(forResource: "phrasebook", withExtension: "json") else {
            throw PhrasebookError.resourceMissing
        }
        let data = try Data(contentsOf: url)
        return try decode(data)
    }

    /// Real byte size of the bundled JSON, or nil when unavailable. Used by the
    /// Models screen to show actual storage instead of a made-up size.
    public static func bundledByteSize() -> Int64? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: PhrasebookBundleToken.self)
        #endif
        guard let url = bundle.url(forResource: "phrasebook", withExtension: "json"),
              let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let size = values.fileSize else {
            return nil
        }
        return Int64(size)
    }
}

final class PhrasebookBundleToken {}

// MARK: - Engine

/// A deterministic, offline, exact-phrase translation engine.
///
/// It is deliberately narrow: it only translates phrases that are present in
/// its curated dataset. It never translates word-by-word, never guesses, and
/// every result carries a "limited" notice that the UI must display. It exists
/// so the keyboard has a real, testable, license-clean on-device path while
/// general-purpose neural engines are evaluated separately.
public final class OfflinePhrasebookEngine: TranslationEngine, @unchecked Sendable {
    public static let engineID = "offline.phrasebook"

    public let id: String
    public let displayName: String
    public let kind: EngineKind = .phrasebook
    public let isOffline: Bool = true
    public let engineDescription: String

    private let loader: @Sendable () throws -> PhrasebookDataset
    private let lock = NSLock()
    private var datasetCache: PhrasebookDataset?
    private var indexCache: [String: [String: PhrasebookEntry]]?
    private var failureCache: Error?

    public init(
        id: String = OfflinePhrasebookEngine.engineID,
        displayName: String = "Offline Phrasebook",
        engineDescription: String = "Bundled exact-phrase phrasebook for English, Modern Standard Arabic, and experimental Iraqi Arabic. Not general-purpose translation.",
        loader: @escaping @Sendable () throws -> PhrasebookDataset = { try PhrasebookDataset.bundled() }
    ) {
        self.id = id
        self.displayName = displayName
        self.engineDescription = engineDescription
        self.loader = loader
    }

    public convenience init(dataset: PhrasebookDataset) {
        self.init(loader: { dataset })
    }

    // MARK: Lazy loading

    // `NSLock` protects cached state. Dataset loading happens once, on the first
    // background call that needs it, never during keyboard key handling.
    private func loadIndex() throws -> (dataset: PhrasebookDataset, index: [String: [String: PhrasebookEntry]]) {
        lock.lock()
        if let dataset = datasetCache, let index = indexCache {
            lock.unlock()
            return (dataset, index)
        }
        if let failureCache {
            lock.unlock()
            throw failureCache
        }
        lock.unlock()

        do {
            let dataset = try loader()
            var index: [String: [String: PhrasebookEntry]] = [:]
            for entry in dataset.entries {
                for (languageID, text) in entry.texts {
                    let key = TextUtilities.normalizedForLookup(text)
                    guard !key.isEmpty else { continue }
                    if index[languageID]?[key] == nil {
                        index[languageID, default: [:]][key] = entry
                    }
                }
            }
            lock.lock()
            datasetCache = dataset
            indexCache = index
            lock.unlock()
            return (dataset, index)
        } catch {
            lock.lock()
            failureCache = error
            lock.unlock()
            throw error
        }
    }

    public func loadedMetadata() throws -> (version: String, license: String, entryCount: Int, languageIDs: [String]) {
        let loaded = try loadIndex()
        return (loaded.dataset.version, loaded.dataset.license, loaded.dataset.entries.count, loaded.dataset.languageIDs.sorted())
    }

    // MARK: TranslationEngine

    public func availability() async -> EngineAvailability {
        do {
            _ = try loadIndex()
            return .ready
        } catch {
            return .unavailable("The bundled phrasebook could not be loaded.")
        }
    }

    public func capabilities(for pair: LanguagePair) async -> EngineCapabilities {
        let languages: Set<String>
        if let loaded = try? loadIndex() {
            languages = loaded.dataset.languageIDs
        } else {
            languages = []
        }
        return EngineCapabilities(
            sourceLanguageIDs: languages,
            targetLanguageIDs: languages,
            supportedStyles: [.natural],
            quality: .phrasebookOnly,
            requiresDownload: false,
            isKeyboardUsable: true,
            notes: "Exact curated phrases only; no general translation."
        )
    }

    public func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput {
        if Task.isCancelled { throw TranslationError.cancelled }
        let userText = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userText.isEmpty else { throw TranslationError.emptyText }

        let loaded: (dataset: PhrasebookDataset, index: [String: [String: PhrasebookEntry]])
        do {
            loaded = try loadIndex()
        } catch {
            throw TranslationError.engineUnavailable(engineID: id, reason: "The bundled phrasebook could not be loaded.")
        }

        guard request.style == .natural else {
            throw TranslationError.styleUnsupported(style: request.style, engineName: displayName)
        }

        let key = TextUtilities.normalizedForLookup(userText)
        guard let entry = loaded.index[request.sourceLanguageID]?[key],
              let translated = entry.texts[request.targetLanguageID],
              !translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.phraseNotFound
        }

        var notices: [TranslationNotice] = [.phrasebookLimited]
        if request.sourceLanguageID == "ar-IQ" || request.targetLanguageID == "ar-IQ" {
            notices.append(.iraqiExperimental)
        }
        return EngineTranslationOutput(text: translated, notices: notices)
    }

    public func cancelAll() async {
        // Exact-phrase lookup is short and non-blocking; there is nothing to cancel.
    }
}
