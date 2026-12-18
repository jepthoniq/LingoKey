import SwiftUI

struct PrivacyView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showClearHistory = false
    @State private var showClearFavorites = false
    @State private var showDeleteAll = false
    @State private var statusMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                summaryCard
                storageCard
                clipboardCard
                fullAccessCard
                systemTranslationCard
                controlsCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(ScreenBackground())
        .navigationTitle("Privacy & Data")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Clear all history?", isPresented: $showClearHistory, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) {
                model.clearHistory()
                statusMessage = "History cleared."
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Clear all favorites?", isPresented: $showClearFavorites, titleVisibility: .visible) {
            Button("Clear favorites", role: .destructive) {
                model.clearFavorites()
                statusMessage = "Favorites cleared."
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete all local translation data?", isPresented: $showDeleteAll, titleVisibility: .visible) {
            Button("Delete history, favorites & cache", role: .destructive) {
                Task {
                    await model.deleteAllLocalData()
                    statusMessage = "History, favorites, and the in-memory cache were deleted. Your settings were kept."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes saved history, favorites, and the in-memory translation cache on this device. It does not change your settings.")
        }
    }

    // MARK: Cards

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Private by default", systemImage: "lock.shield.fill")
                .font(.headline)
                .foregroundStyle(Brand.accent)
            bullet("No keystroke collection. What you type goes to the app you're typing in, plus the text immediately before the cursor is read only when you tap Translate in the LingoKey keyboard.")
            bullet("No logging of raw text, clipboard contents, or translations. LingoKey has no analytics SDK, no crash-reporting SDK, no ads, and no accounts.")
            bullet("No LingoKey server. LingoKey operates no backend and sells no paid API, subscription, or in-app purchase.")
            bullet("User-initiated only. LingoKey doesn't translate while you type; you tap Translate.")
        }
        .card()
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("What is stored on this device", systemImage: "internaldrive")
                .font(.headline)
            bullet("Settings: source/target language, tone, auto-detect, history opt-in, clipboard suggestion opt-in, haptics, preferred engine, and welcome status. Stored in the shared App Group preferences.")
            bullet("History (opt-in, default off): up to \(TranslationLimits.historyLimit) recent translations, stored in a local JSON file. Includes the source and translated text, language IDs, engine name, quality, and timestamp.")
            bullet("Favorites: only translations you explicitly favorite. Stored in the same local JSON file.")
            bullet("In-memory cache: up to 16 in-memory results to avoid recomputing identical requests; cleared on memory warnings, on app relaunch, or from Settings.")
            bullet("No dates, contacts, location, identifiers, or usage analytics are collected.")
        }
        .card()
    }

    private var clipboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Clipboard", systemImage: "doc.on.clipboard")
                .font(.headline)
            bullet("Clipboard suggestions are off by default. When you turn them on and allow Full Access, the keyboard reads the clipboard once when it becomes active, to decide whether to show a compact \"Translate copied text?\" suggestion.")
            bullet("LingoKey never monitors the clipboard in the background. It doesn't read the clipboard while keys are being typed.")
            bullet("The suggestion is never auto-translated or auto-inserted; it waits for your tap. Identical clipboard content is de-duplicated using a salted local fingerprint and isn't suggested repeatedly.")
            bullet("The toolbar clipboard button reads the clipboard only when you tap it. Clipboard text is never logged or added to history just for reading it.")
        }
        .card()
    }

    private var fullAccessCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("What Full Access is used for", systemImage: "key")
                .font(.headline)
            bullet("Without Full Access: the keyboard can type in English and Arabic, use its built-in layouts, read shared settings, and translate exact phrases with the bundled offline phrasebook. The system gives extensions read-only access to shared app containers and no network access.")
            bullet("With Full Access: the keyboard can write shared history to the App Group container and read the clipboard for the optional features above. LingoKey uses no network access in the keyboard.")
            bullet("If Full Access is off, clipboard buttons show a clear message instead of failing silently, and keyboard history saves are skipped. Everything essential still works.")
        }
        .card()
    }

    private var systemTranslationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Apple Translation in the app", systemImage: "sparkles")
                .font(.headline)
            bullet("When Apple Translation is used, the LingoKey app hands the text to Apple's system Translation framework. LingoKey doesn't operate a translation server and adds no tracking.")
            bullet("Language pairs and downloads are managed by iOS. Availability is checked live, and unavailable pairs or Simulators are reported honestly. Apple's handling of system translation is governed by Apple's terms and iOS settings.")
            bullet("The keyboard extension never uses Apple Translation, never makes network requests, and never downloads models.")
        }
        .card()
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Your controls", systemImage: "trash")
                .font(.headline)
            Text("History: \(model.history.count) saved · Favorites: \(model.favorites.count) saved")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button(role: .destructive) {
                    showClearHistory = true
                } label: {
                    Text("Delete history")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.history.isEmpty)

                Button(role: .destructive) {
                    showClearFavorites = true
                } label: {
                    Text("Delete favorites")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.favorites.isEmpty)
            }
            Button(role: .destructive) {
                showDeleteAll = true
            } label: {
                Label("Delete history, favorites & cache", systemImage: "trash.fill")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(Brand.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Settings and the bundled phrasebook are not deleted by these actions. Deleting data on one device doesn't affect any other device because nothing is synced.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Brand.accent)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
