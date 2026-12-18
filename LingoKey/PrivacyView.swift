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
        .navigationTitle("الخصوصية والبيانات")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("مسح كل السجل؟", isPresented: $showClearHistory, titleVisibility: .visible) {
            Button("مسح السجل", role: .destructive) {
                model.clearHistory()
                statusMessage = "تم مسح السجل."
            }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("مسح كل المفضلة؟", isPresented: $showClearFavorites, titleVisibility: .visible) {
            Button("مسح المفضلة", role: .destructive) {
                model.clearFavorites()
                statusMessage = "تم مسح المفضلة."
            }
            Button("إلغاء", role: .cancel) {}
        }
        .confirmationDialog("حذف كل بيانات الترجمة المحلية؟", isPresented: $showDeleteAll, titleVisibility: .visible) {
            Button("حذف السجل والمفضلة والذاكرة المؤقتة", role: .destructive) {
                Task {
                    await model.deleteAllLocalData()
                    statusMessage = "تم حذف السجل والمفضلة والذاكرة المؤقتة. احتُفظ بإعداداتك."
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("سيحذف هذا السجل المحفوظ والمفضلة وذاكرة الترجمة المؤقتة على هذا الجهاز. لا يغيّر إعداداتك.")
        }
    }

    // MARK: Cards

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("خاص افتراضيًا", systemImage: "lock.shield.fill")
                .font(.headline)
                .foregroundStyle(Brand.accent)
            bullet("لا جمع لضغطات المفاتيح. ما تكتبه يذهب إلى التطبيق الذي تكتب فيه، ويُقرأ النص الذي يسبق المؤشر فقط عند الضغط على «ترجمة» في لوحة مفاتيح LingoKey.")
            bullet("لا تسجيل للنص الخام أو محتوى الحافظة أو الترجمات. لا يملك LingoKey حزمة تحليلات أو تقارير أعطال أو إعلانات أو حسابات.")
            bullet("لا خادم LingoKey. لا يشغّل LingoKey أي خدمة خلفية ولا يبيع واجهة برمجة مدفوعة أو اشتراكًا أو شراءً داخل التطبيق.")
            bullet("بمبادرة المستخدم فقط. لا يترجم LingoKey أثناء الكتابة؛ أنت تضغط «ترجمة».")
        }
        .card()
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("ما يُخزَّن على هذا الجهاز", systemImage: "internaldrive")
                .font(.headline)
            bullet("الإعدادات: لغة المصدر والهدف والنبرة والكشف التلقائي وتفعيل السجل وتفعيل اقتراحات الحافظة والردود اللمسية والمحرك المفضل وحالة الترحيب. تُخزَّن في تفضيلات مجموعة التطبيقات المشتركة.")
            bullet("السجل (اختياري، متوقف افتراضيًا): حتى \(TranslationLimits.historyLimit) ترجمة حديثة، في ملف JSON محلي. يشمل النص المصدر والمترجم ومعرّفات اللغات واسم المحرك والجودة والوقت.")
            bullet("المفضلة: فقط الترجمات التي تفضّلها صراحةً. تُخزَّن في الملف المحلي نفسه.")
            bullet("ذاكرة مؤقتة: حتى 16 نتيجة في الذاكرة لتجنب إعادة حساب الطلبات المتطابقة؛ تُفرَّغ عند تحذير الذاكرة أو إعادة تشغيل التطبيق أو من الإعدادات.")
            bullet("لا تُجمع التواريخ أو جهات الاتصال أو الموقع أو المعرّفات أو تحليلات الاستخدام.")
        }
        .card()
    }

    private var clipboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("الحافظة", systemImage: "doc.on.clipboard")
                .font(.headline)
            bullet("اقتراحات الحافظة متوقفة افتراضيًا. عند تفعيلها والسماح بالوصول الكامل، تقرأ لوحة المفاتيح الحافظة مرة واحدة عند تفعيلها لتقرر عرض اقتراح مختصر «ترجمة النص المنسوخ؟».")
            bullet("لا يراقب LingoKey الحافظة في الخلفية أبدًا. ولا يقرأها أثناء كتابة المفاتيح.")
            bullet("لا يُترجم الاقتراح أو يُدرج تلقائيًا؛ ينتظر ضغطتك. يُستبعد محتوى الحافظة المتطابق عبر بصمة محلية مملّحة فلا يُقترح مرارًا.")
            bullet("زر الحافظة في الشريط يقرأ الحافظة فقط عند ضغطه. لا يُسجَّل نص الحافظة ولا يُضاف إلى السجل لمجرد قراءته.")
        }
        .card()
    }

    private var fullAccessCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("فيمَ يُستخدم الوصول الكامل", systemImage: "key")
                .font(.headline)
            bullet("دون الوصول الكامل: تستطيع لوحة المفاتيح الكتابة بالإنجليزية والعربية، واستخدام تخطيطاتها، وقراءة الإعدادات المشتركة، وترجمة العبارات المحددة بكتاب العبارات دون اتصال. يمنح النظام للإضافات وصولًا للقراءة فقط إلى حاويات التطبيق المشتركة ودون شبكة.")
            bullet("مع الوصول الكامل: تستطيع لوحة المفاتيح كتابة السجل المشترك في حاوية مجموعة التطبيقات وقراءة الحافظة للميزات الاختيارية أعلاه. لا يستخدم LingoKey أي وصول شبكي في لوحة المفاتيح.")
            bullet("إذا كان الوصول الكامل متوقفًا، تعرض أزرار الحافظة رسالة واضحة بدلًا من الفشل الصامت، وتُتخطى عمليات حفظ السجل من لوحة المفاتيح. كل الأساسيات تظل تعمل.")
        }
        .card()
    }

    private var systemTranslationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("ترجمة Apple في التطبيق", systemImage: "sparkles")
                .font(.headline)
            bullet("عند استخدام ترجمة Apple، يسلّم تطبيق LingoKey النص إلى إطار الترجمة النظامي من Apple. لا يشغّل LingoKey خادم ترجمة ولا يضيف تتبّعًا.")
            bullet("أزواج اللغات والتنزيلات يديرها iOS. يُتحقق من التوفر مباشرةً، وتُبلَّغ الأزواج غير المتاحة أو المحاكي بصدق. يخضع تعامل Apple مع الترجمة النظامية لشروط Apple وإعدادات iOS.")
            bullet("إضافة لوحة المفاتيح لا تستخدم ترجمة Apple أبدًا، ولا تجري طلبات شبكة، ولا تنزّل نماذج.")
        }
        .card()
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("أدواتك", systemImage: "trash")
                .font(.headline)
            Text("السجل: \(model.history.count) محفوظ · المفضلة: \(model.favorites.count) محفوظ")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button(role: .destructive) {
                    showClearHistory = true
                } label: {
                    Text("حذف السجل")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.history.isEmpty)

                Button(role: .destructive) {
                    showClearFavorites = true
                } label: {
                    Text("حذف المفضلة")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.favorites.isEmpty)
            }
            Button(role: .destructive) {
                showDeleteAll = true
            } label: {
                Label("حذف السجل والمفضلة والذاكرة المؤقتة", systemImage: "trash.fill")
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
            Text("لا تحذف هذه الإجراءات الإعدادات أو كتاب العبارات المضمّن. حذف البيانات على جهاز لا يؤثر على جهاز آخر لأنه لا تتم مزامنة أي شيء.")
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
