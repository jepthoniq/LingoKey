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
                    Label("تبديل المصدر والهدف", systemImage: "arrow.left.arrow.right")
                }
                Toggle("الكشف التلقائي عن المصدر", isOn: autoDetectBinding)
                Picker("النبرة", selection: styleBinding) {
                    ForEach(TranslationStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
            } header: {
                Text("الاتجاه الحالي")
            } footer: {
                Text("يستخدم الكشف التلقائي إطار NaturalLanguage من Apple على الجهاز. لا يكتشف العربية العراقية تلقائيًا أبدًا؛ اخترها صراحةً. الأنماط غير «طبيعي» يرفضها المحركون التي لا تدعمها بصراحة.")
            }

            Section {
                ForEach(filteredLanguages) { language in
                    languageRow(language)
                }
            } header: {
                Text("قائمة اللغات")
            } footer: {
                Text("الإدراج هنا ليس وعدًا بالدعم. يغطي كتاب العبارات دون اتصال الإنجليزية والعربية الفصحى ومجموعة صغيرة تجريبية من العربية العراقية. يعتمد دعم ترجمة Apple على الزوج والجهاز والتنزيلات التي يديرها iOS، ويُتحقق منه وقت التشغيل في التطبيق (على الأجهزة الفعلية فقط). تخطيطات الكتابة في لوحة المفاتيح متاحة للإنجليزية والعربية.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScreenBackground())
        .navigationTitle("اللغات")
        .searchable(text: $searchText, prompt: "ابحث في اللغات")
    }

    // MARK: Controls

    private var sourcePicker: some View {
        Picker("المصدر", selection: sourceBinding) {
            Text("الكشف التلقائي").tag("__auto__")
            ForEach(TranslationLanguage.catalog) { language in
                Label(language.arabicName, image: language.flagAssetName ?? "globe").tag(language.id)
            }
        }
    }

    private var targetPicker: some View {
        Picker("الهدف", selection: targetBinding) {
            ForEach(TranslationLanguage.catalog) { language in
                Label(language.arabicName, image: language.flagAssetName ?? "globe").tag(language.id)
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
                    LanguageFlag(languageID: language.id, size: 22)
                    Text(language.arabicName)
                        .font(.subheadline.weight(.semibold))
                    if language.isExperimental {
                        Text("تجريبية")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.12), in: Capsule())
                    }
                }
                Text("\(language.nativeName) · \(language.bcp47) · \(language.direction == .rtl ? "يمين إلى يسار" : "يسار إلى يمين")")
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
            tags.append(language.isExperimental ? "كتاب العبارات: عبارات محددة تجريبية" : "كتاب العبارات: عبارات محددة")
        }
        if language.appleLanguageIdentifier != nil {
            tags.append("ترجمة Apple: تُتحقق لكل زوج")
        }
        if language.id == "en" {
            tags.append("تخطيط كتابة إنجليزي")
        } else if language.id == "ar" || language.id == "ar-IQ" {
            tags.append("تخطيط كتابة عربي")
        }
        if tags.isEmpty {
            tags.append("مدرجة فقط؛ لا يدّعي أي محرك دعمها بعد")
        }
        return tags.joined(separator: " · ")
    }
}
