import Foundation
import SwiftUI
import UIKit
import Translation

/// Host-app state. Owns the app's engine registry, translation manager, local
/// library, model-pack manager, and shared settings. Nothing here uploads data
/// or logs user text.
@MainActor
final class AppModel: ObservableObject {
    let preferences: SharedPreferences
    let systemEngine: SystemTranslationEngine
    let googleEngine: GoogleTranslationEngine
    let lingvaEngine: LingvaTranslationEngine
    let phrasebookEngine: OfflinePhrasebookEngine
    let registry: EngineRegistry
    let detector: NaturalLanguageDetector
    let translationManager: TranslationManager
    let library: TranslationLibrary
    let modelManager: ModelManager

    @Published var settings: SharedSettings
    @Published private(set) var history: [SavedTranslation] = []
    @Published private(set) var favorites: [SavedTranslation] = []
    @Published private(set) var packs: [ModelPack] = []
    @Published private(set) var modelStates: [String: ModelPackState] = [:]
    @Published private(set) var storageUsageBytes: Int64 = 0
    @Published private(set) var routes: [EngineRoute] = []

    init() {
        let preferences = SharedPreferences.shared
        self.preferences = preferences
        self.settings = preferences.settings

        let systemEngine = SystemTranslationEngine()
        let googleEngine = GoogleTranslationEngine()
        let lingvaEngine = LingvaTranslationEngine()
        let phrasebookEngine = OfflinePhrasebookEngine()
        self.systemEngine = systemEngine
        self.googleEngine = googleEngine
        self.lingvaEngine = lingvaEngine
        self.phrasebookEngine = phrasebookEngine
        // Google is listed first so it wins ties; Lingva is the free web
        // fallback, then Apple Translation and the offline phrasebook.
        let registry = EngineRegistry(engines: [googleEngine, lingvaEngine, systemEngine, phrasebookEngine])
        self.registry = registry
        let detector = NaturalLanguageDetector()
        self.detector = detector
        self.translationManager = TranslationManager(registry: registry, detector: detector)

        let library = TranslationLibrary(fileURL: AppStorageLocation.libraryFileURL())
        self.library = library
        self.history = library.history()
        self.favorites = library.favorites()

        self.modelManager = ModelManager(
            packs: Self.makePacks(),
            installedDirectory: AppStorageLocation.modelDirectory(),
            stateFileURL: AppStorageLocation.modelStateFileURL(),
            downloader: nil
        )
    }

    // MARK: Pack catalog
    //
    // Only the bundled, project-authored phrasebook is offered in this build.
    // No unvetted or restrictively licensed weights are shipped or fetched.

    private static func makePacks() -> [ModelPack] {
        let phrasebookSize = PhrasebookDataset.bundledByteSize()
        return [
            ModelPack(
                id: OfflinePhrasebookEngine.engineID,
                name: "كتاب العبارات دون اتصال",
                detail: "عبارات محددة من إعداد المشروع للإنجليزية والعربية الفصحى. مضمّنة في التطبيق وإضافة لوحة المفاتيح.",
                sourceLanguageIDs: ["en", "ar"],
                targetLanguageIDs: ["en", "ar"],
                licenseName: "CC0-1.0 (مجموعة البيانات)",
                sourceURL: nil,
                byteSize: phrasebookSize,
                isBundled: true
            )
        ]
    }

    // MARK: Lifecycle

    func bootstrap() async {
        refreshLibrary()
        let packs = await modelManager.allPacks()
        let states = await modelManager.allStates()
        let usage = await modelManager.storageUsageBytes()
        self.packs = packs
        self.modelStates = states
        self.storageUsageBytes = usage
        await refreshRoutes()
    }

    func refreshRoutes() async {
        let storedSource = TranslationLanguage.language(for: settings.sourceLanguageID)?.id ?? "en"
        let storedTarget = TranslationLanguage.language(for: settings.targetLanguageID)?.id ?? "ar"
        let source = storedSource == storedTarget ? "en" : storedSource
        let target = storedTarget == source ? "ar" : storedTarget
        let pair = LanguagePair(sourceID: source, targetID: target)
        routes = await registry.routes(for: pair, style: settings.style, preferredEngineID: settings.preferredEngineID)
    }

    func handleMemoryWarning() async {
        await translationManager.clearCache()
    }

    // MARK: Settings

    func updateSettings(_ change: (inout SharedSettings) -> Void) {
        let updated = preferences.update(change)
        settings = updated
        Task { await refreshRoutes() }
    }

    func completeOnboarding() {
        updateSettings { $0.hasCompletedOnboarding = true }
    }

    func replayOnboarding() {
        updateSettings { $0.hasCompletedOnboarding = false }
    }

    // MARK: Library

    func refreshLibrary() {
        history = library.history()
        favorites = library.favorites()
    }

    func recordHistoryIfEnabled(_ result: TranslationResult) {
        guard settings.historyEnabled else { return }
        library.recordHistory(from: result, historyEnabled: true)
        history = library.history()
    }

    func isFavorite(_ result: TranslationResult) -> Bool {
        library.isFavorite(result)
    }

    func toggleFavorite(_ result: TranslationResult) {
        if library.isFavorite(result) {
            let matches = favorites.filter { saved in
                saved.sourceText == result.sourceText
                    && saved.translatedText == result.translatedText
                    && saved.sourceLanguageID == result.sourceLanguageID
                    && saved.targetLanguageID == result.targetLanguageID
                    && saved.style == result.style
            }
            for match in matches {
                library.removeFavorite(id: match.id)
            }
        } else {
            library.addFavorite(from: result)
        }
        favorites = library.favorites()
    }

    func isFavorite(_ saved: SavedTranslation) -> Bool {
        favorites.contains { favoriteContentMatches($0, saved) }
    }

    func toggleFavorite(_ saved: SavedTranslation) {
        let matches = favorites.filter { favoriteContentMatches($0, saved) }
        if !matches.isEmpty {
            for match in matches {
                library.removeFavorite(id: match.id)
            }
        } else {
            library.addFavorite(saved)
        }
        favorites = library.favorites()
    }

    private func favoriteContentMatches(_ lhs: SavedTranslation, _ rhs: SavedTranslation) -> Bool {
        lhs.sourceText == rhs.sourceText
            && lhs.translatedText == rhs.translatedText
            && lhs.sourceLanguageID == rhs.sourceLanguageID
            && lhs.targetLanguageID == rhs.targetLanguageID
            && lhs.style == rhs.style
    }

    func removeHistory(id: UUID) {
        library.removeHistory(id: id)
        history = library.history()
    }

    func clearHistory() {
        library.clearHistory()
        history = library.history()
    }

    func removeFavorite(id: UUID) {
        library.removeFavorite(id: id)
        favorites = library.favorites()
    }

    func clearFavorites() {
        library.deleteAllFavorites()
        favorites = library.favorites()
    }

    func clearTranslationCache() async {
        await translationManager.clearCache()
    }

    func deleteAllLocalData() async {
        library.deleteAllData()
        refreshLibrary()
        await translationManager.clearCache()
    }

    // MARK: Display helpers

    func displayName(for languageID: String) -> String {
        TranslationLanguage.language(for: languageID)?.arabicName ?? languageID
    }

    func route(forEngineID engineID: String) -> EngineRoute? {
        routes.first { $0.engineID == engineID }
    }
}
