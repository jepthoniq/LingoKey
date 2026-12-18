import SwiftUI

struct LanguagesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""

    private var filteredLanguages: [TranslationLanguage] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return TranslationLanguage.catalog }
        return TranslationLanguage.catalog.filter { language in
            language.englishName.lowercased().contains(query)
                || language.nativeName.lowercased().contains(query)
                || language.id.lowercased().contains(query)
                || language.bcp47.lowercased().contains(query)
        }
    }

    var body: some View {
        List {
            Section {
                sourcePicker
                targetPicker
                Button {
                    swapLanguages()
                } label: {
                    Label("Swap source and target", systemImage: "arrow.left.arrow.right")
                }
                Toggle("Auto-detect source", isOn: autoDetectBinding)
                Picker("Tone", selection: styleBinding) {
                    ForEach(TranslationStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
            } header: {
                Text("Current direction")
            } footer: {
                Text("Auto-detect uses Apple's NaturalLanguage framework on device. It never auto-detects Iraqi Arabic; select Iraqi Arabic explicitly. Tones other than Natural are rejected honestly by engines that don't support them.")
            }

            Section {
                ForEach(filteredLanguages) { language in
                    languageRow(language)
                }
            } header: {
                Text("Language catalog")
            } footer: {
                Text("Being listed here is not a support promise. The offline phrasebook covers English, Modern Standard Arabic, and a small experimental Iraqi Arabic phrase set. Apple Translation support depends on the pair, device, and iOS-managed downloads, and is checked at runtime in the app (physical devices only). Keyboard typing layouts are available for English and Arabic.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScreenBackground())
        .navigationTitle("Languages")
        .searchable(text: $searchText, prompt: "Search languages")
    }

    // MARK: Controls

    private var sourcePicker: some View {
        Picker("Source", selection: sourceBinding) {
            Text("Auto-detect").tag("__auto__")
            ForEach(TranslationLanguage.catalog) { language in
                Text(language.displayName).tag(language.id)
            }
        }
    }

    private var targetPicker: some View {
        Picker("Target", selection: targetBinding) {
            ForEach(TranslationLanguage.catalog) { language in
                Text(language.displayName).tag(language.id)
            }
        }
    }

    private var autoDetectBinding: Binding<Bool> {
        Binding(
            get: { model.settings.autoDetectSource },
            set: { newValue in
                model.updateSettings { $0.autoDetectSource = newValue }
            }
        )
    }

    private var styleBinding: Binding<TranslationStyle> {
        Binding(
            get: { model.settings.style },
            set: { newValue in
                model.updateSettings { $0.style = newValue }
            }
        )
    }

    private var sourceBinding: Binding<String> {
        Binding(
            get: { model.settings.autoDetectSource ? "__auto__" : model.settings.sourceLanguageID },
            set: { newValue in
                model.updateSettings { settings in
                    if newValue == "__auto__" {
                        settings.autoDetectSource = true
                        return
                    }
                    let oldSource = settings.sourceLanguageID
                    if settings.targetLanguageID == newValue && oldSource != newValue {
                        settings.targetLanguageID = oldSource
                    }
                    settings.sourceLanguageID = newValue
                    settings.autoDetectSource = false
                }
            }
        )
    }

    private var targetBinding: Binding<String> {
        Binding(
            get: { model.settings.targetLanguageID },
            set: { newValue in
                model.updateSettings { settings in
                    if settings.sourceLanguageID == newValue && !settings.autoDetectSource {
                        let oldTarget = settings.targetLanguageID
                        if oldTarget != newValue {
                            settings.sourceLanguageID = oldTarget
                        }
                    }
                    settings.targetLanguageID = newValue
                }
            }
        )
    }

    private func swapLanguages() {
        model.updateSettings { settings in
            let oldSource = settings.sourceLanguageID
            settings.sourceLanguageID = settings.targetLanguageID
            settings.targetLanguageID = oldSource
            settings.autoDetectSource = false
        }
    }

    // MARK: Rows

    private func languageRow(_ language: TranslationLanguage) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: language.direction == .rtl ? "text.alignright" : "text.alignleft")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Brand.accent)
                .frame(width: 28, height: 28)
                .background(Brand.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(language.englishName)
                        .font(.subheadline.weight(.semibold))
                    if language.isExperimental {
                        Text("EXPERIMENTAL")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.12), in: Capsule())
                    }
                }
                Text("\(language.nativeName) · \(language.bcp47) · \(language.direction == .rtl ? "RTL" : "LTR")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(supportLine(for: language))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }

    private func supportLine(for language: TranslationLanguage) -> String {
        var tags: [String] = []
        if language.phrasebookIdentifier != nil {
            tags.append(language.isExperimental ? "Phrasebook: experimental exact phrases" : "Phrasebook: exact phrases")
        }
        if language.appleLanguageIdentifier != nil {
            tags.append("Apple Translation: checked per pair")
        }
        if language.id == "en" {
            tags.append("English typing layout")
        } else if language.id == "ar" || language.id == "ar-IQ" {
            tags.append("Arabic typing layout")
        }
        if tags.isEmpty {
            tags.append("Listed only; no engine claims support yet")
        }
        return tags.joined(separator: " · ")
    }
}
