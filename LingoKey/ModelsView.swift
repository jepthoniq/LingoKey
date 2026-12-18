import SwiftUI

struct ModelsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var engineRoutes: [EngineRoute] = []
    @State private var isRefreshing = false

    private var activePair: LanguagePair {
        let storedSource = TranslationLanguage.language(for: model.settings.sourceLanguageID)?.id ?? "en"
        let storedTarget = TranslationLanguage.language(for: model.settings.targetLanguageID)?.id ?? "ar"
        let source = storedSource == storedTarget ? "en" : storedSource
        let target = storedTarget == source ? "ar" : storedTarget
        return LanguagePair(sourceID: source, targetID: target)
    }

    private var routeKey: String {
        "\(model.settings.sourceLanguageID)|\(model.settings.targetLanguageID)|\(model.settings.style.rawValue)"
    }

    var body: some View {
        List {
            Section {
                ForEach(model.packs) { pack in
                    packRow(pack)
                }
            } header: {
                Text("الحزم المضمّنة")
            } footer: {
                Text("مجموعة بيانات كتاب العبارات من إعداد المشروع ومنشورة بموجب CC0-1.0. وهي مضمّنة داخل التطبيق وإضافة لوحة المفاتيح معًا، حتى تتمكن لوحة المفاتيح من ترجمة العبارات المحددة المعروفة دون اتصال ودون وصول كامل أو تنزيلات.")
            }

            Section {
                ForEach(Array(model.registry.engines.enumerated()), id: \.offset) { _, engine in
                    EngineStatusCard(
                        engine: engine,
                        route: engineRoutes.first { $0.engineID == engine.id },
                        pair: activePair,
                        tone: model.settings.style
                    )
                }
            } header: {
                Text("محركات الترجمة من \(model.displayName(for: activePair.sourceID)) ← \(model.displayName(for: activePair.targetID))")
            } footer: {
                Text("تُستعلم الحالة مباشرةً: القدرات تأتي من كل محرك ومن LanguageAvailability من Apple. تعمل ترجمة Apple داخل مهمة الترجمة في التطبيق المضيف فقط، ولا تتوفر في إضافة لوحة المفاتيح أو المحاكي. الأنماط المدعومة مذكورة لكل محرك؛ والأنماط غير المدعومة تُرفض برسالة صريحة.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("لا توجد حزم نماذج عصبية قابلة للتنزيل في هذا الإصدار", systemImage: "tray")
                        .font(.subheadline.weight(.semibold))
                    Text("لا يشحن LingoKey أو ينزّل أوزان نماذج غير مُدقّقة. يدعم مدير الحزم التثبيت والتقدم والإلغاء وإعادة المحاولة ومحاسبة التخزين والإزالة لحزمة مستقبلية مُراجَعة الترخيص، لكن لا يوجد رابط تنزيل مُعدّ ولا تظهر عناصر تنزيل وهمية.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
            } header: {
                Text("حزم النماذج القابلة للتنزيل")
            } footer: {
                Text("أزواج لغات ترجمة Apple يديرها iOS، وليس خادم LingoKey. عندما يحتاج الزوج إلى تنزيل، يعرضه iOS عبر جلسة الترجمة النظامية.")
            }

            Section("الذاكرة والتخزين") {
                LabeledContent("ذاكرة الترجمة المؤقتة", value: "حتى 16 نتيجة، في الذاكرة فقط")
                LabeledContent("تفريغ الذاكرة المؤقتة", value: "عند تحذير الذاكرة أو من الإعدادات")
                LabeledContent("موارد الترجمة النظامية", value: "يديرها iOS")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScreenBackground())
        .navigationTitle("النماذج والحزم")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await refreshAll() }
                } label: {
                    if isRefreshing {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(isRefreshing)
                .accessibilityLabel("تحديث حالة المحركات")
            }
        }
        .task(id: routeKey) {
            await loadRoutes()
        }
        .refreshable {
            await refreshAll()
        }
    }

    private func loadRoutes() async {
        let pair = activePair
        let style = model.settings.style
        engineRoutes = await model.registry.routes(for: pair, style: style, preferredEngineID: nil)
    }

    private func refreshAll() async {
        isRefreshing = true
        await model.bootstrap()
        await loadRoutes()
        isRefreshing = false
    }

    @ViewBuilder
    private func packRow(_ pack: ModelPack) -> some View {
        let state = model.modelStates[pack.id] ?? (pack.isBundled ? .installed : .notInstalled)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "book.closed.fill")
                .font(.title3)
                .foregroundStyle(Brand.accent)
                .frame(width: 34, height: 34)
                .background(Brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(pack.name)
                        .font(.subheadline.weight(.semibold))
                    if pack.isBundled {
                        Text("مضمّنة")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Brand.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Brand.accent.opacity(0.12), in: Capsule())
                    }
                }
                Text(pack.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("الترخيص: \(pack.licenseName) · \(Brand.formatBytes(pack.byteSize)) · مجموعة بيانات الإصدار 1.0.0")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                HStack(spacing: 5) {
                    Image(systemName: state == .installed ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(state == .installed ? Color.green : Color.secondary)
                    Text(packStateLabel(state))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func packStateLabel(_ state: ModelPackState) -> String {
        switch state {
        case .notInstalled:
            return "غير مثبّتة"
        case .downloading(let progress):
            return "جارٍ التنزيل \(Int((progress * 100).rounded()))٪"
        case .installed:
            return "مثبّتة ونشطة"
        case .failed(let message):
            return "فشلت: \(message)"
        }
    }
}

private struct EngineStatusCard: View {
    let engine: any TranslationEngine
    let route: EngineRoute?
    let pair: LanguagePair
    let tone: TranslationStyle

    private var kindLabel: String {
        switch engine.kind {
        case .system:
            return "إطار النظام"
        case .phrasebook:
            return "كتاب عبارات مضمّن"
        case .webService:
            return "خدمة ترجمة عبر الشبكة"
        case .neuralModel:
            return "حزمة نموذج عصبي"
        }
    }

    private var statusText: String {
        guard let route else { return "لم تُستعلم الحالة بعد." }
        if !route.supportsPair {
            return "لا تدّعي دعم هذا الزوج."
        }
        if case .ready = route.availability, !route.supportsStyle {
            return "الزوج مدعوم، لكن نمط \(tone.displayName) غير مدعوم."
        }
        return Brand.availabilityLabel(route.availability)
    }

    private var statusColor: Color {
        guard let route else { return .secondary }
        if !route.supportsPair { return .secondary }
        if case .ready = route.availability, !route.supportsStyle { return .orange }
        return Brand.availabilityColor(route.availability)
    }

    private var pairLabel: String {
        let source = TranslationLanguage.language(for: pair.sourceID)?.arabicName ?? pair.sourceID
        let target = TranslationLanguage.language(for: pair.targetID)?.arabicName ?? pair.targetID
        return "\(source) ← \(target)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.displayName)
                        .font(.subheadline.weight(.semibold))
                    Text("\(kindLabel) · \(engine.id)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                if let route {
                    QualityBadge(quality: route.capabilities.quality)
                }
            }

            Text(engine.engineDescription)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text("للزوج \(pairLabel): \(statusText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(statusColor)
                        .fixedSize(horizontal: false, vertical: true)
                    if let route {
                        Text("الأنماط: \(styleList(route.capabilities.supportedStyles)) · إضافة لوحة المفاتيح: \(route.capabilities.isKeyboardUsable ? "نعم" : "لا")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(route.capabilities.notes)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func styleList(_ styles: Set<TranslationStyle>) -> String {
        let ordered = TranslationStyle.allCases.filter { styles.contains($0) }.map(\.displayName)
        return ordered.isEmpty ? "لا شيء" : ordered.joined(separator: "، ")
    }
}
