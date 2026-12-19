import Foundation

/// Appearance chosen for the app interface and the keyboard. `system` follows
/// the device setting; `light` and `dark` force day or night mode.
public enum KeyboardAppearanceMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark
}

/// Preferences shared by the host app and keyboard extension through the App
/// Group's UserDefaults suite. The keyboard only reads settings. When the
/// shared suite is unavailable (or settings were never written), safe defaults
/// apply: English -> Modern Standard Arabic, history OFF, clipboard
/// suggestions OFF, haptics ON, appearance follows the system.
public struct SharedSettings: Codable, Equatable, Sendable {
    public var sourceLanguageID: String
    public var targetLanguageID: String
    public var style: TranslationStyle
    public var autoDetectSource: Bool
    public var historyEnabled: Bool
    public var clipboardSuggestionsEnabled: Bool
    public var hapticsEnabled: Bool
    public var appearanceMode: KeyboardAppearanceMode
    public var preferredEngineID: String?
    public var hasCompletedOnboarding: Bool

    public init(
        sourceLanguageID: String = "en",
        targetLanguageID: String = "ar",
        style: TranslationStyle = .natural,
        autoDetectSource: Bool = false,
        historyEnabled: Bool = false,
        clipboardSuggestionsEnabled: Bool = false,
        hapticsEnabled: Bool = true,
        appearanceMode: KeyboardAppearanceMode = .system,
        preferredEngineID: String? = nil,
        hasCompletedOnboarding: Bool = false
    ) {
        self.sourceLanguageID = sourceLanguageID
        self.targetLanguageID = targetLanguageID
        self.style = style
        self.autoDetectSource = autoDetectSource
        self.historyEnabled = historyEnabled
        self.clipboardSuggestionsEnabled = clipboardSuggestionsEnabled
        self.hapticsEnabled = hapticsEnabled
        self.appearanceMode = appearanceMode
        self.preferredEngineID = preferredEngineID
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.sourceLanguageID = try container.decodeIfPresent(String.self, forKey: .sourceLanguageID) ?? "en"
        self.targetLanguageID = try container.decodeIfPresent(String.self, forKey: .targetLanguageID) ?? "ar"
        self.style = try container.decodeIfPresent(TranslationStyle.self, forKey: .style) ?? .natural
        self.autoDetectSource = try container.decodeIfPresent(Bool.self, forKey: .autoDetectSource) ?? false
        self.historyEnabled = try container.decodeIfPresent(Bool.self, forKey: .historyEnabled) ?? false
        self.clipboardSuggestionsEnabled = try container.decodeIfPresent(Bool.self, forKey: .clipboardSuggestionsEnabled) ?? false
        self.hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        self.appearanceMode = try container.decodeIfPresent(KeyboardAppearanceMode.self, forKey: .appearanceMode) ?? .system
        self.preferredEngineID = try container.decodeIfPresent(String.self, forKey: .preferredEngineID)
        self.hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
    }
}

/// Thread-safe wrapper over the App Group defaults. Keys are stored
/// individually so one process writing a key does not overwrite unrelated keys
/// written by the other process. No text, clipboard content, or translation is
/// ever stored here.
public final class SharedPreferences: @unchecked Sendable {
    public static let shared = SharedPreferences()

    private let defaults: UserDefaults
    private let lock = NSLock()
    private let prefix = "lingokey.settings."

    public init(userDefaults: UserDefaults? = nil) {
        if let userDefaults {
            self.defaults = userDefaults
        } else if let suite = UserDefaults(suiteName: AppStorageLocation.appGroupIdentifier) {
            self.defaults = suite
        } else {
            self.defaults = .standard
        }
    }

    public var settings: SharedSettings {
        lock.lock()
        defer { lock.unlock() }
        return loadLocked()
    }

    @discardableResult
    public func update(_ change: (inout SharedSettings) -> Void) -> SharedSettings {
        lock.lock()
        defer { lock.unlock() }
        var current = loadLocked()
        change(&current)
        saveLocked(current)
        return current
    }

    public func resetToDefaults() -> SharedSettings {
        SharedSettings()
    }

    // MARK: Private (lock held by caller)

    private func loadLocked() -> SharedSettings {
        var settings = SharedSettings()
        if let value = defaults.string(forKey: prefix + "sourceLanguageID"), TranslationLanguage.language(for: value) != nil {
            settings.sourceLanguageID = value
        }
        if let value = defaults.string(forKey: prefix + "targetLanguageID"), TranslationLanguage.language(for: value) != nil {
            settings.targetLanguageID = value
        }
        if let raw = defaults.string(forKey: prefix + "style"), let style = TranslationStyle(rawValue: raw) {
            settings.style = style
        }
        settings.autoDetectSource = bool(forKey: "autoDetectSource", default: settings.autoDetectSource)
        settings.historyEnabled = bool(forKey: "historyEnabled", default: settings.historyEnabled)
        settings.clipboardSuggestionsEnabled = bool(forKey: "clipboardSuggestionsEnabled", default: settings.clipboardSuggestionsEnabled)
        settings.hapticsEnabled = bool(forKey: "hapticsEnabled", default: settings.hapticsEnabled)
        settings.hasCompletedOnboarding = bool(forKey: "hasCompletedOnboarding", default: settings.hasCompletedOnboarding)
        if let raw = defaults.string(forKey: prefix + "appearanceMode"),
           let mode = KeyboardAppearanceMode(rawValue: raw) {
            settings.appearanceMode = mode
        }
        let engine = defaults.string(forKey: prefix + "preferredEngineID")
        settings.preferredEngineID = (engine?.isEmpty ?? true) ? nil : engine
        return settings
    }

    private func saveLocked(_ settings: SharedSettings) {
        defaults.set(settings.sourceLanguageID, forKey: prefix + "sourceLanguageID")
        defaults.set(settings.targetLanguageID, forKey: prefix + "targetLanguageID")
        defaults.set(settings.style.rawValue, forKey: prefix + "style")
        defaults.set(settings.autoDetectSource, forKey: prefix + "autoDetectSource")
        defaults.set(settings.historyEnabled, forKey: prefix + "historyEnabled")
        defaults.set(settings.clipboardSuggestionsEnabled, forKey: prefix + "clipboardSuggestionsEnabled")
        defaults.set(settings.hapticsEnabled, forKey: prefix + "hapticsEnabled")
        defaults.set(settings.appearanceMode.rawValue, forKey: prefix + "appearanceMode")
        defaults.set(settings.hasCompletedOnboarding, forKey: prefix + "hasCompletedOnboarding")
        if let preferred = settings.preferredEngineID, !preferred.isEmpty {
            defaults.set(preferred, forKey: prefix + "preferredEngineID")
        } else {
            defaults.removeObject(forKey: prefix + "preferredEngineID")
        }
    }

    private func bool(forKey key: String, default defaultValue: Bool) -> Bool {
        let fullKey = prefix + key
        guard defaults.object(forKey: fullKey) != nil else { return defaultValue }
        return defaults.bool(forKey: fullKey)
    }
}
