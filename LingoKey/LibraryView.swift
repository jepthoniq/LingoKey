import SwiftUI
import UIKit

enum LibrarySection: String, CaseIterable, Identifiable {
    case history = "السجل"
    case favorites = "المفضلة"

    var id: String { rawValue }
}

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var section: LibrarySection = .history

    var body: some View {
        VStack(spacing: 0) {
            Picker("قسم المكتبة", selection: $section) {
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
        .navigationTitle("المكتبة")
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
                            Text("السجل متوقف")
                                .font(.subheadline.weight(.semibold))
                            Text("لا تُحفظ الترجمات الجديدة. فعّل السجل من الإعدادات إذا أردت أن يحتفظ التطبيق ولوحة المفاتيح بأحدث الترجمات على هذا الجهاز. تبقى الإدخالات الحالية حتى تمسحها.")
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
                        "لا يوجد سجل بعد",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("عندما يكون السجل مفعّلًا، تُحفظ الترجمات التي تُجريها في التطبيق هنا على هذا الجهاز. المفضلة دائمًا بإجراء صريح.")
                    )
                    .padding(.top, 28)
                } else {
                    HStack {
                        Text("محفوظ على هذا الجهاز")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            Label("مسح السجل", systemImage: "trash")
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
                                deleteTitle: "حذف من السجل",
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
        .confirmationDialog("مسح كل السجل؟", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("مسح السجل", role: .destructive) {
                model.clearHistory()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("سيحذف هذا كل إدخالات السجل المحفوظة (\(model.history.count)) من هذا الجهاز. لا يتأثر ذلك بالمفضلة.")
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
                        "لا توجد مفضلة بعد",
                        systemImage: "heart",
                        description: Text("اضغط «مفضلة» على ترجمة في التطبيق أو القلب على إدخال في السجل ليبقى هنا. لا يُحفظ شيء في المفضلة تلقائيًا.")
                    )
                    .padding(.top, 28)
                } else {
                    HStack {
                        Text("محفوظ منك صراحةً")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            Label("مسح المفضلة", systemImage: "trash")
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
                                deleteTitle: "إزالة من المفضلة",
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
        .confirmationDialog("مسح كل المفضلة؟", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("مسح المفضلة", role: .destructive) {
                model.clearFavorites()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("سيحذف هذا كل المفضلة (\(model.favorites.count)) من هذا الجهاز.")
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
        TranslationLanguage.language(for: saved.sourceLanguageID)?.arabicName ?? saved.sourceLanguageID
    }

    private var targetName: String {
        TranslationLanguage.language(for: saved.targetLanguageID)?.arabicName ?? saved.targetLanguageID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(sourceName) ← \(targetName)")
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
                    Label(didCopy ? "تم النسخ" : "نسخ", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(action: onToggleFavorite) {
                    Label(isFavorite ? "في المفضلة" : "مفضلة", systemImage: isFavorite ? "heart.fill" : "heart")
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
