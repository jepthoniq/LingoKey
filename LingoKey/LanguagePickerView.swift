import SwiftUI

/// Two-column language chooser used from the Home screen. It mirrors the
/// keyboard-app picker: one column per side, a swap control in the middle, and
/// a checkmark that applies the choice.
struct LanguagePickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var sourceID: String = "en"
    @State private var targetID: String = "ar"

    private var languages: [TranslationLanguage] {
        TranslationLanguage.catalog
    }

    var body: some View {
        ZStack {
            Brand.heroGradient
                .ignoresSafeArea()

            VStack(spacing: 14) {
                header
                HStack(alignment: .top, spacing: 10) {
                    column(title: "المصدر", selectedID: sourceID, isSource: true)
                    swapButton
                    column(title: "الهدف", selectedID: targetID, isSource: false)
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
        .onAppear {
            sourceID = model.settings.sourceLanguageID
            targetID = model.settings.targetLanguageID
        }
    }

    private var header: some View {
        ZStack {
            Text("تغيير اللغة")
                .font(.headline)
                .foregroundStyle(.white)
            HStack {
                Spacer()
                Button(action: apply) {
                    Image(systemName: "checkmark")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.18), in: Circle())
                }
                .accessibilityLabel("تطبيق اللغة")
            }
        }
        .frame(height: 40)
    }

    private var swapButton: some View {
        Button {
            let oldSource = sourceID
            sourceID = targetID
            targetID = oldSource
        } label: {
            Image(systemName: "arrow.left.arrow.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.18), in: Circle())
        }
        .accessibilityLabel("تبديل اللغتين")
        .padding(.top, 26)
    }

    private func column(title: String, selectedID: String, isSource: Bool) -> some View {
        VStack(alignment: isSource ? .trailing : .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.65))
                .padding(.horizontal, 8)

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(languages) { language in
                        Button {
                            select(language.id, isSource: isSource)
                        } label: {
                            HStack(spacing: 7) {
                                if isSource {
                                    Text(language.arabicName)
                                    Spacer(minLength: 0)
                                    LanguageFlag(languageID: language.id, size: 20)
                                } else {
                                    LanguageFlag(languageID: language.id, size: 20)
                                    Text(language.arabicName)
                                    Spacer(minLength: 0)
                                }
                            }
                            .font(.subheadline.weight(language.id == selectedID ? .bold : .regular))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(language.id == selectedID ? Color.white.opacity(0.20) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func select(_ id: String, isSource: Bool) {
        if isSource {
            if id == targetID {
                targetID = sourceID
            }
            sourceID = id
        } else {
            if id == sourceID {
                sourceID = targetID
            }
            targetID = id
        }
    }

    private func apply() {
        model.updateSettings { settings in
            settings.sourceLanguageID = sourceID
            settings.targetLanguageID = targetID
            settings.autoDetectSource = false
        }
        dismiss()
    }
}
