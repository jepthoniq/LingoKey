import SwiftUI
import UIKit

enum LibrarySection: String, CaseIterable, Identifiable {
    case history = "History"
    case favorites = "Favorites"

    var id: String { rawValue }
}

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var section: LibrarySection = .history

    var body: some View {
        VStack(spacing: 0) {
            Picker("Library section", selection: $section) {
                ForEach(LibrarySection.allCases) { item in
                    Text("\(item.rawValue) (\(count(for: item)))").tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)

            switch section {
            case .history:
                HistoryView()
            case .favorites:
                FavoritesView()
            }
        }
        .background(ScreenBackground())
        .navigationTitle("Library")
    }

    private func count(for section: LibrarySection) -> Int {
        switch section {
        case .history: return model.history.count
        case .favorites: return model.favorites.count
        }
    }
}

// MARK: - History screen

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showClearConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !model.settings.historyEnabled {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "clock.badge.exclamationmark")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("History is off")
                                .font(.subheadline.weight(.semibold))
                            Text("New translations are not saved. Turn on History in Settings if you want the app and keyboard to keep recent translations on this device. Existing entries stay until you clear them.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14)
                    .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                if model.history.isEmpty {
                    ContentUnavailableView(
                        "No history yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("When history is on, translations you make in the app are saved here on this device. Favorites are always explicit.")
                    )
                    .padding(.top, 28)
                } else {
                    HStack {
                        Text("Saved on this device")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            Label("Clear history", systemImage: "trash")
                                .font(.footnote.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    LazyVStack(spacing: 12) {
                        ForEach(model.history) { saved in
                            SavedTranslationCard(
                                saved: saved,
                                isFavorite: model.isFavorite(saved),
                                deleteTitle: "Delete from history",
                                onToggleFavorite: { model.toggleFavorite(saved) },
                                onDelete: { model.removeHistory(id: saved.id) }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .confirmationDialog("Clear all history?", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) {
                model.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all \(model.history.count) saved history entries from this device. Favorites are not affected.")
        }
    }
}

// MARK: - Favorites screen

struct FavoritesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showClearConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if model.favorites.isEmpty {
                    ContentUnavailableView(
                        "No favorites yet",
                        systemImage: "heart",
                        description: Text("Tap Favorite on a translation in the app or the heart on a history entry to keep it here. Nothing is saved to favorites automatically.")
                    )
                    .padding(.top, 28)
                } else {
                    HStack {
                        Text("Saved explicitly by you")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            Label("Clear favorites", systemImage: "trash")
                                .font(.footnote.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    LazyVStack(spacing: 12) {
                        ForEach(model.favorites) { saved in
                            SavedTranslationCard(
                                saved: saved,
                                isFavorite: true,
                                deleteTitle: "Remove from favorites",
                                onToggleFavorite: { model.removeFavorite(id: saved.id) },
                                onDelete: { model.removeFavorite(id: saved.id) }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .confirmationDialog("Clear all favorites?", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("Clear favorites", role: .destructive) {
                model.clearFavorites()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all \(model.favorites.count) favorites from this device.")
        }
    }
}

// MARK: - Shared saved translation card

struct SavedTranslationCard: View {
    let saved: SavedTranslation
    let isFavorite: Bool
    let deleteTitle: String
    let onToggleFavorite: () -> Void
    let onDelete: () -> Void
    @State private var didCopy = false

    private var sourceName: String {
        TranslationLanguage.language(for: saved.sourceLanguageID)?.englishName ?? saved.sourceLanguageID
    }

    private var targetName: String {
        TranslationLanguage.language(for: saved.targetLanguageID)?.englishName ?? saved.targetLanguageID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(sourceName) → \(targetName)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("\(saved.engineName) · \(Brand.relativeDate(saved.createdAt))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                QualityBadge(quality: saved.quality)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(saved.sourceText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: direction(for: saved.sourceLanguageID) == .rtl ? .trailing : .leading)
                    .environment(\.layoutDirection, direction(for: saved.sourceLanguageID) == .rtl ? .rightToLeft : .leftToRight)
                    .lineLimit(4)
                Divider()
                Text(saved.translatedText)
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: direction(for: saved.targetLanguageID) == .rtl ? .trailing : .leading)
                    .environment(\.layoutDirection, direction(for: saved.targetLanguageID) == .rtl ? .rightToLeft : .leftToRight)
                    .textSelection(.enabled)
            }
            .padding(12)
            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 8) {
                Button {
                    UIPasteboard.general.string = saved.translatedText
                    didCopy = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        didCopy = false
                    }
                } label: {
                    Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(action: onToggleFavorite) {
                    Label(isFavorite ? "Favorited" : "Favorite", systemImage: isFavorite ? "heart.fill" : "heart")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isFavorite ? Color.pink : Brand.accent)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer(minLength: 0)

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(deleteTitle)
            }
        }
        .card()
    }

    private func direction(for languageID: String) -> TextDirection {
        TranslationLanguage.language(for: languageID)?.direction ?? .ltr
    }
}
