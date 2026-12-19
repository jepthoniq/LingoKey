import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var cacheMessage: String?

    var body: some View {
        List {
            Section {
                Picker("المحرك المفضل", selection: preferredEngineBinding) {
                    Text("تلقائي (موصى به)").tag("__auto__")
                    ForEach(Array(model.registry.engines.enumerated()), id: \.offset) { _, engine in
                        Text(engine.displayName).tag(engine.id)
                    }
                }

                Button {
                    Task {
                        await model.clearTranslationCache()
                        cacheMessage = "تم تفريغ ذاكرة الترجمة المؤقتة."
                    }
                } label: {
                    Label("تفريغ ذاكرة الترجمة المؤقتة", systemImage: "arrow.triangle.2.circlepath")
                }

                if let cacheMessage {
                    Text(cacheMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("محرك الترجمة")
            } footer: {
                Text("يختار الوضع التلقائي ترجمة Apple عندما يستطيع فعليًا معالجة الزوج والنمط، وإلا يستخدم كتاب العبارات دون اتصال حيث يغطي الزوج. فرض محرك واحد يجعل الإخفاقات صريحة: مثلًا، يفشل النص الحر في كتاب العبارات برسالة «غير موجود في كتاب العبارات» بدلًا من التبديل الصامت بين المحركات.")
            }

            Section {
                Toggle("حفظ السجل على هذا الجهاز", isOn: historyBinding)
            } header: {
                Text("السجل")
            } footer: {
                Text("متوقف افتراضيًا. عند تفعيله، تُحفظ الترجمات التي تشغّلها صراحةً محليًا (حتى \(TranslationLimits.historyLimit) إدخالًا) لتراجعها في المكتبة. إيقافه يوقف الحفظ الجديد؛ تبقى الإدخالات الحالية حتى تمسحها. لا يُرفع أي شيء.")
            }

            Section {
                Picker("المظهر", selection: appearanceBinding) {
                    Text("تلقائي (حسب النظام)").tag(KeyboardAppearanceMode.system)
                    Text("نهاري").tag(KeyboardAppearanceMode.light)
                    Text("ليلي").tag(KeyboardAppearanceMode.dark)
                }
            } header: {
                Text("المظهر")
            } footer: {
                Text("يتبع الوضع التلقائي إعداد الجهاز. يُطبَّق الاختيار على التطبيق ولوحة المفاتيح عند توفر مشاركة الإعدادات بينهما؛ ويمكنك أيضًا تبديل مظهر لوحة المفاتيح مباشرة من زر الشمس/القمر في شريط أدواتها.")
            }

            Section {
                Toggle("اقتراح ترجمة النص المنسوخ", isOn: clipboardBinding)
                Toggle("ردود فعل لمسية", isOn: hapticsBinding)
            } header: {
                Text("لوحة مفاتيح LingoKey")
            } footer: {
                Text("عند تفعيل اقتراحات الحافظة والسماح بالوصول الكامل، تُترجم آخر نص منسوخ تلقائيًا مرة واحدة فقط لكل عملية نسخ وتُعرض الترجمة في فقاعة للعرض دون إدراج أو نسخ. لا تراقب الحافظة في الخلفية، ولا تسجّل محتواها. مفتاح الترجمة يعيد عرض الفقاعة أو يترجم الحافظة عند الطلب. الكتابة وترجمة كتاب العبارات تعملان دون الوصول الكامل. تنطبق الردود اللمسية على مفاتيح لوحة المفاتيح.")
            }

            Section("التعلّم والدعم") {
                NavigationLink {
                    PrivacyView()
                } label: {
                    Label("الخصوصية والبيانات", systemImage: "lock.shield")
                }
                NavigationLink {
                    HelpView()
                } label: {
                    Label("المساعدة والإعداد", systemImage: "questionmark.circle")
                }
                Button {
                    model.replayOnboarding()
                } label: {
                    Label("إعادة عرض شاشة الترحيب", systemImage: "sparkles")
                }
            }

            Section {
                LabeledContent("الإصدار", value: appVersion)
                LabeledContent("السعر", value: "مجاني")
                LabeledContent("الحسابات", value: "لا توجد")
                LabeledContent("الإعلانات والتحليلات", value: "لا توجد")
                LabeledContent("المشتريات داخل التطبيق", value: "لا توجد")
                LabeledContent("خوادم LingoKey", value: "لا توجد")
                LabeledContent("حقوق النشر", value: "© 2026 حسين علي الجبوري")
            } header: {
                Text("حول")
            } footer: {
                Text("LingoKey لوحة مفاتيح ترجمة مجانية تعمل دون اتصال وبمبادرة منك. لا تضمّن نموذج ترجمة عصبيًا؛ راجع «المساعدة والإعداد» لمعرفة ما يفعله كل مسار ترجمة بالتحديد.\n\nHussein Ali Al-Jabouri · حسين علي الجبوري")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScreenBackground())
        .navigationTitle("الإعدادات")
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private var preferredEngineBinding: Binding<String> {
        Binding(
            get: { model.settings.preferredEngineID ?? "__auto__" },
            set: { newValue in
                model.updateSettings { settings in
                    settings.preferredEngineID = newValue == "__auto__" ? nil : newValue
                }
            }
        )
    }

    private var historyBinding: Binding<Bool> {
        Binding(
            get: { model.settings.historyEnabled },
            set: { newValue in
                model.updateSettings { $0.historyEnabled = newValue }
            }
        )
    }

    private var clipboardBinding: Binding<Bool> {
        Binding(
            get: { model.settings.clipboardSuggestionsEnabled },
            set: { newValue in
                model.updateSettings { $0.clipboardSuggestionsEnabled = newValue }
            }
        )
    }

    private var appearanceBinding: Binding<KeyboardAppearanceMode> {
        Binding(
            get: { model.settings.appearanceMode },
            set: { newValue in
                model.updateSettings { $0.appearanceMode = newValue }
            }
        )
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(
            get: { model.settings.hapticsEnabled },
            set: { newValue in
                model.updateSettings { $0.hapticsEnabled = newValue }
            }
        )
    }
}
