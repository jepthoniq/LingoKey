import Foundation

/// Locations for on-device data. When the App Group container is available
/// (always for the host app, and for the keyboard when Full Access / shared
/// container access is available) both processes use the same library file.
/// Otherwise each process falls back to its own sandbox.
public enum AppStorageLocation {
    public static let appGroupIdentifier = "group.com.lingokey.app"

    public static func sharedContainerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    public static func dataDirectory() -> URL {
        if let container = sharedContainerURL() {
            return container.appendingPathComponent("LingoKeyData", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("LingoKeyData", isDirectory: true)
    }

    public static func libraryFileURL() -> URL {
        dataDirectory().appendingPathComponent("translation-library.json", isDirectory: false)
    }

    public static func modelDirectory() -> URL {
        dataDirectory().appendingPathComponent("ModelPacks", isDirectory: true)
    }

    public static func modelStateFileURL() -> URL {
        dataDirectory().appendingPathComponent("model-packs.json", isDirectory: false)
    }

    public static func isUsingSharedContainer() -> Bool {
        sharedContainerURL() != nil
    }
}
