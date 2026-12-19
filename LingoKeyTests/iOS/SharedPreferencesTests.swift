import XCTest
@testable import LingoKey

/// Verifies the App Group preferences wrapper shared by the app and keyboard.
/// Each test uses its own throwaway suite so the real `group.com.lingokey.app`
/// domain is never touched.
final class SharedPreferencesTests: XCTestCase {
    private let keyPrefix = "lingokey.settings."
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "com.lingokey.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testFreshSuiteUsesSafeDocumentedDefaults() {
        let settings = SharedPreferences(userDefaults: defaults).settings
        XCTAssertEqual(settings.sourceLanguageID, "en")
        XCTAssertEqual(settings.targetLanguageID, "ar")
        XCTAssertEqual(settings.style, .natural)
        XCTAssertFalse(settings.autoDetectSource)
        XCTAssertFalse(settings.historyEnabled)
        XCTAssertFalse(settings.clipboardSuggestionsEnabled)
        XCTAssertTrue(settings.hapticsEnabled)
        XCTAssertEqual(settings.appearanceMode, .system)
        XCTAssertNil(settings.preferredEngineID)
        XCTAssertFalse(settings.hasCompletedOnboarding)
    }

    func testUpdatePersistsAcrossInstances() {
        let first = SharedPreferences(userDefaults: defaults)
        first.update { settings in
            settings.sourceLanguageID = "ar"
            settings.targetLanguageID = "en"
            settings.style = .formal
            settings.autoDetectSource = true
            settings.historyEnabled = true
            settings.clipboardSuggestionsEnabled = true
            settings.hapticsEnabled = false
            settings.appearanceMode = .dark
            settings.preferredEngineID = "apple.translation"
            settings.hasCompletedOnboarding = true
        }

        let reloaded = SharedPreferences(userDefaults: defaults).settings
        XCTAssertEqual(reloaded.sourceLanguageID, "ar")
        XCTAssertEqual(reloaded.targetLanguageID, "en")
        XCTAssertEqual(reloaded.style, .formal)
        XCTAssertTrue(reloaded.autoDetectSource)
        XCTAssertTrue(reloaded.historyEnabled)
        XCTAssertTrue(reloaded.clipboardSuggestionsEnabled)
        XCTAssertFalse(reloaded.hapticsEnabled)
        XCTAssertEqual(reloaded.appearanceMode, .dark)
        XCTAssertEqual(reloaded.preferredEngineID, "apple.translation")
        XCTAssertTrue(reloaded.hasCompletedOnboarding)
    }

    func testUpdateDoesNotTouchUnrelatedKeys() {
        defaults.set("keep-me", forKey: "unrelated.key")
        defaults.set(42, forKey: "another.key")

        SharedPreferences(userDefaults: defaults).update { $0.historyEnabled = true }

        XCTAssertEqual(defaults.string(forKey: "unrelated.key"), "keep-me")
        XCTAssertEqual(defaults.integer(forKey: "another.key"), 42)
    }

    func testClearingPreferredEngineRemovesStoredValue() {
        let preferences = SharedPreferences(userDefaults: defaults)
        preferences.update { $0.preferredEngineID = "offline.phrasebook" }
        XCTAssertEqual(preferences.settings.preferredEngineID, "offline.phrasebook")

        preferences.update { $0.preferredEngineID = nil }
        XCTAssertNil(preferences.settings.preferredEngineID)
    }

    func testResetToDefaultsReturnsDocumentedDefaults() {
        let preferences = SharedPreferences(userDefaults: defaults)
        preferences.update { $0.historyEnabled = true }
        XCTAssertEqual(preferences.resetToDefaults(), SharedSettings())
    }

    func testPreferencesOnlyWriteKnownSettingKeysAndNoTextContent() {
        let preferences = SharedPreferences(userDefaults: defaults)
        preferences.update { settings in
            settings.sourceLanguageID = "ar"
            settings.targetLanguageID = "fr"
            settings.style = .natural
            settings.historyEnabled = true
            settings.clipboardSuggestionsEnabled = true
            settings.preferredEngineID = "offline.phrasebook"
        }

        let allowedSuffixes: Set<String> = [
            "sourceLanguageID", "targetLanguageID", "style", "autoDetectSource",
            "historyEnabled", "clipboardSuggestionsEnabled", "hapticsEnabled",
            "appearanceMode", "hasCompletedOnboarding", "preferredEngineID"
        ]
        let writtenKeys = defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix(keyPrefix) }
        XCTAssertFalse(writtenKeys.isEmpty)
        for key in writtenKeys {
            XCTAssertTrue(
                allowedSuffixes.contains(String(key.dropFirst(keyPrefix.count))),
                "Unexpected preferences key written: \(key)"
            )
            if let value = defaults.object(forKey: key) as? String {
                // Only short identifiers/style names are ever stored here, never
                // clipboard contents, keystrokes, or translated text.
                XCTAssertLessThanOrEqual(value.count, 40, "Unexpectedly long value for \(key)")
            }
        }
    }
}
