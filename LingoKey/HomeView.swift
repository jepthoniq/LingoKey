import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var viewModel = HomeViewModel()
    @StateObject private var coordinator = SystemTranslationCoordinator()
    @State private var copiedRequestID: UUID?

    private let examples = [
        "مرحبًا",
        "كيف حالك؟",
        "أين المطار؟",
        "شكرًا جزيلًا"
    ]

    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(spacing: 16) {
                    engineSummary
                    languageBar
                    inputCard
                    exampleChips
                    actionArea
                    if let errorMessage = viewModel.errorMessage {
                        errorBanner(errorMessage)
                    }
                    if let result = viewModel.result {
                        resultCard(result)
                    }
                    privacyFootnote
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("LingoKey")
        .navigationBarTitleDisplayMode(.inline)        .translationTask(coordinator.configuration) { session in
            await coordinator.handle(session: session)
        }
        .onAppear {
            Task { await model.refreshRoutes() }
        }
        .onDisappear {
            viewModel.cancel(coordinator: coordinator)
            coordinator.reset()
        }
        .onChange(of: viewModel.inputText) { _, newValue in
            if newValue.count > TranslationLimits.maxCharacters {
                viewModel.inputText = String(newValue.prefix(TranslationLimits.maxCharacters))
            }
            viewModel.clearError()
        }
    }

    // MARK: Engine summary

    @ViewBuilder
    private var engineSummary: some View {
        let headline = headlineRoute
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: headline?.kind == .system ? "sparkles" : (headline?.kind == .webService ? "globe" : "book.closed.fill"))
                .font(.title3)
                .foregroundStyle(Brand.accent)
                .frame(width: 30, height: 30)
                .background(Brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(headline?.engineName ?? "لا يوجد محرك متاح لهذا الاختيار")
                    .font(.subheadline.weight(.semibold))
                if let headline {
                    Text(availabilityText(for: headline))
                        .font(.caption)
                        .foregroundStyle(Brand.availabilityColor(headline.availability))
                        .fixedSize(horizontal: false, vertical: true)
                    if !headline.supportsStyle {
                        Text("نمط \(model.settings.style.displayName) غير متاح من هذا المحرك.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                } else {
                    Text("تحقق من شاشة النماذج أو اختر زوج لغات مدعومًا والنمط «طبيعي».")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if let headline {
                Text(headline.capabilities.quality == .general ? "عامة" : (headline.capabilities.quality == .phrasebookOnly ? "عبارات" : "تجريبية"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Brand.qualityColor(headline.capabilities.quality))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Brand.qualityColor(headline.capabilities.quality).opacity(0.12), in: Capsule())
            }
        }
        .card(padding: 12)
    }

    private var headlineRoute: EngineRoute? {
        let pairRoutes = model.routes.filter { $0.supportsPair }
        let usable = pairRoutes.filter { $0.availability.isUsable && $0.supportsStyle }
        if let best = usable.max(by: { $0.score < $1.score }) {
            return best
        }
        return pairRoutes.max(by: { $0.score < $1.score })
    }

    private func availabilityText(for route: EngineRoute) -> String {
        switch route.availability {
        case .ready:
            switch route.kind {
            case .system:
                return "الزوج مثبّت وجاهز على هذا الجهاز."
            case .webService:
                return "ترجمة Google جاهزة (تحتاج اتصالًا بالشبكة)."
            case .phrasebook:
                return "كتاب العبارات دون اتصال جاهز."
            case .neuralModel:
                return "حزمة النموذج جاهزة."
            }
        case .needsDownload(let reason):
            return reason
        case .unavailable(let reason):
            return reason
        }
    }

    // MARK: Language bar

    private var languageBar: some View {
        HStack(spacing: 8) {
            Menu {
                Section("المصدر (من)") {
                    Button {
                        model.updateSettings { $0.autoDetectSource = true }
                    } label: {
                        if model.settings.autoDetectSource {
                            Label("الكشف التلقائي", systemImage: "checkmark")
                        } else {
                            Text("الكشف التلقائي")
                        }
                    }
                    ForEach(TranslationLanguage.catalog) { language in
                        Button {
                            selectSource(language.id)
                        } label: {
                            let title = "\(language.flagEmoji) \(language.arabicName)"
                            if !model.settings.autoDetectSource && model.settings.sourceLanguageID == language.id {
                                Label(title, systemImage: "checkmark")
                            } else {
                                Text(title)
                            }
                        }
                    }
                }
            } label: {
                languagePill(caption: "من", value: sourceDisplayName, languageID: model.settings.autoDetectSource ? "auto" : model.settings.sourceLanguageID, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button {
                swapLanguages()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Brand.accent)
                    .frame(width: 38, height: 44)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تبديل اللغتين")

            Menu {
                Section("الهدف (إلى)") {
                    ForEach(TranslationLanguage.catalog) { language in
                        Button {
                            selectTarget(language.id)
                        } label: {
                            let title = "\(language.flagEmoji) \(language.arabicName)"
                            if model.settings.targetLanguageID == language.id {
                                Label(title, systemImage: "checkmark")
                            } else {
                                Text(title)
                            }
                        }
                    }
                }
            } label: {
                languagePill(caption: "إلى", value: targetDisplayName, languageID: model.settings.targetLanguageID, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
    }

    private var sourceDisplayName: String {
        if model.settings.autoDetectSource {
            return "الكشف التلقائي"
        }
        return TranslationLanguage.language(for: model.settings.sourceLanguageID)?.arabicName ?? "اختر"
    }

    private var targetDisplayName: String {
        TranslationLanguage.language(for: model.settings.targetLanguageID)?.arabicName ?? "اختر"
    }

    private func languagePill(caption: String, value: String, languageID: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(caption.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                LanguageFlag(languageID: languageID, size: 18)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func selectSource(_ id: String) {
        viewModel.cancel(coordinator: coordinator)
        model.updateSettings { settings in
            let oldSource = settings.sourceLanguageID
            if settings.targetLanguageID == id && oldSource != id {
                settings.targetLanguageID = oldSource
            }
            settings.sourceLanguageID = id
            settings.autoDetectSource = false
        }
    }

    private func selectTarget(_ id: String) {
        viewModel.cancel(coordinator: coordinator)
        model.updateSettings { settings in
            if settings.sourceLanguageID == id && !settings.autoDetectSource {
                let oldTarget = settings.targetLanguageID
                if oldTarget != id {
                    settings.sourceLanguageID = oldTarget
                }
            }
            settings.targetLanguageID = id
        }
    }

    private func swapLanguages() {
        viewModel.cancel(coordinator: coordinator)
        model.updateSettings { settings in
            let oldSource = settings.sourceLanguageID
            settings.sourceLanguageID = settings.targetLanguageID
            settings.targetLanguageID = oldSource
            settings.autoDetectSource = false
        }
    }

    // MARK: Input

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("النص المراد ترجمته")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                toneMenu
            }

            ZStack(alignment: .topLeading) {
                if viewModel.inputText.isEmpty {
                    Text("اكتب أو الصق النص هنا (حتى \(TranslationLimits.maxCharacters) حرفًا)")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $viewModel.inputText)
                    .font(.body)
                    .frame(minHeight: 112)
                    .scrollContentBackground(.hidden)
                    .textInputAutocapitalization(.sentences)
                    .autocorrectionDisabled(false)
            }

            Divider()

            HStack {
                Text("الإنجليزية والعربية تُكتبان كلٌّ باتجاهه.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(viewModel.characterCount)/\(TranslationLimits.maxCharacters)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(viewModel.characterCount > TranslationLimits.maxCharacters ? .red : .secondary)
            }
        }
        .card()
    }

    private var toneMenu: some View {
        Menu {
            ForEach(TranslationStyle.allCases) { style in
                Button {
                    model.updateSettings { $0.style = style }
                } label: {
                    if style == model.settings.style {
                        Label(style.displayName, systemImage: "checkmark")
                    } else {
                        Text(style.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("النبرة")
                    .foregroundStyle(.secondary)
                Text(model.settings.style.displayName)
                    .fontWeight(.semibold)
                    .foregroundStyle(Brand.accent)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
        }
    }

    private var exampleChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("جرّب عبارة محددة من كتاب العبارات دون اتصال")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(examples, id: \.self) { phrase in
                        Button {
                            viewModel.cancel(coordinator: coordinator)
                            viewModel.inputText = phrase
                        } label: {
                            Text(phrase)
                                .font(.footnote.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                                .overlay(Capsule().stroke(Brand.accent.opacity(0.25), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    // MARK: Actions and errors

    @ViewBuilder
    private var actionArea: some View {
        if viewModel.isTranslating {
            HStack(spacing: 12) {
                ProgressView()
                Text("جارٍ الترجمة…")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("إلغاء") {
                    viewModel.cancel(coordinator: coordinator)
                }
                .buttonStyle(.bordered)
            }
            .card(padding: 14)
        } else {
            Button {
                viewModel.translate(model: model, coordinator: coordinator)
            } label: {
                Label("ترجمة", systemImage: "character.bubble.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!viewModel.canTranslate)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("الترجمة غير متاحة")
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.orange.opacity(0.28), lineWidth: 1))
    }

    // MARK: Result

    private func resultCard(_ result: TranslationResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("الترجمة")
                        .font(.headline)
                    Text("\(model.displayName(for: result.sourceLanguageID)) ← \(model.displayName(for: result.targetLanguageID))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                QualityBadge(quality: result.quality)
            }

            DirectedText(text: result.translatedText, languageID: result.targetLanguageID)
                .font(.title3.weight(.medium))
                .textSelection(.enabled)
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            NoticeListView(notices: result.notices)

            HStack(spacing: 6) {
                Image(systemName: "cpu")
                    .font(.caption)
                Text("\(result.engineName) · زمن المحرك \(String(format: "%.1f", result.durationMilliseconds)) مللي ثانية")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            Divider()

            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = result.translatedText
                    copiedRequestID = result.requestID
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        if copiedRequestID == result.requestID {
                            copiedRequestID = nil
                        }
                    }
                } label: {
                    Label(copiedRequestID == result.requestID ? "تم النسخ" : "نسخ", systemImage: copiedRequestID == result.requestID ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    model.toggleFavorite(result)
                } label: {
                    Label(model.isFavorite(result) ? "محفوظة" : "مفضلة", systemImage: model.isFavorite(result) ? "heart.fill" : "heart")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Text(model.settings.historyEnabled
                 ? "حُفظت في السجل على الجهاز."
                 : "السجل متوقف. لن تُحفظ هذه النتيجة إلا إذا أضفتها إلى المفضلة.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    private var privacyFootnote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield")
                .font(.footnote)
                .foregroundStyle(Brand.accent)
            Text("لا تتم الترجمة إلا عند الضغط على «ترجمة». لا يملك LingoKey حسابات أو إعلانات أو تحليلات أو خوادم مدفوعة.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }
}
