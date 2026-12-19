import SwiftUI
import UIKit

struct HelpView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                setupCard
                keyboardUsageCard
                clipboardCard
                appTranslationCard
                troubleshootingCard
                limitsCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(ScreenBackground())
        .navigationTitle("المساعدة والإعداد")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var settingsURL: URL? {
        URL(string: UIApplication.openSettingsURLString)
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("إعداد لوحة مفاتيح LingoKey", systemImage: "keyboard")
                .font(.headline)
            step(1, "افتح تطبيق «الإعدادات» في iOS › عام › لوحة المفاتيح › لوحات المفاتيح › إضافة لوحة مفاتيح جديدة…")
            step(2, "اختر LingoKey، ثم اضغط LingoKey في قائمة لوحات المفاتيح.")
            step(3, "فعّل «السماح بالوصول الكامل» إذا أردت ترجمة Google وLingva عبر الشبكة من لوحة المفاتيح، أو قراءة الحافظة، أو السجل المشترك بين لوحة المفاتيح والتطبيق. الكتابة وترجمة كتاب العبارات تعملان دونه.")
            step(4, "في أي تطبيق، اضغط حقل النص ثم بدّل لوحات المفاتيح بمفتاح الكرة الأرضية حتى تظهر LingoKey.")
            Button {
                if let settingsURL {
                    openURL(settingsURL)
                }
            } label: {
                Label("فتح إعدادات LingoKey في إعدادات iOS", systemImage: "gear")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            Text("يفتح الزر صفحة هذا التطبيق في الإعدادات. أما إعداد لوحة المفاتيح نفسه فيوجد تحت «عام › لوحة المفاتيح».")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    private var keyboardUsageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("استخدام لوحة المفاتيح", systemImage: "character.cursor.ibeam")
                .font(.headline)
            bullet("اكتب بالإنجليزية أو العربية. بدّل التخطيطات بمفتاح EN / ع. الإنجليزية فيها Shift والضغط المزدوج لقفل الأحرف الكبيرة. Shift العربية يفتح صفحة الحركات والهمزات. مفتاح 123 / #+= / ABC يتنقل بين الأرقام والرموز.")
            bullet("اضغط «ترجمة» لترجمة النص الذي يسبق المؤشر مباشرةً (حتى \(TranslationLimits.maxKeyboardContextCharacters) حرفًا من السياق، بعد إزالة المسافات اللاحقة). بدون الوصول الكامل تستخدم لوحة المفاتيح كتاب العبارات المضمّن دون اتصال فقط؛ ومعه تستخدم Google ثم Lingva للترجمة العامة عبر الشبكة، وكتاب العبارات للعبارات المطابقة. بعد نجاح الترجمة، يُستبدل النص المصدر بالترجمة تلقائيًا.")
            bullet("من الشريط العلوي يمكنك اختيار «الكشف التلقائي» كلغة مصدر؛ عندها تتعرف الترجمة على اللغة قبل ترجمتها.")
            bullet("اضغط على شارة لغة المصدر أو الهدف لفتح قائمة «تغيير اللغة» بعجلتين: عجلة المصدر يمينًا (مع «الكشف التلقائي») وعجلة الهدف يسارًا، مع زر تبديل في الوسط وعلامة ✓ للاعتماد. تُحفظ اللغتان المختارتان وتُستعادان عند إعادة فتح لوحة المفاتيح.")
            bullet("يغطي كتاب العبارات الإنجليزية والعربية الفصحى. يترجم العبارات المحددة المُختارة فقط: لا يترجم كلمة بكلمة ولا يختلق نتيجة. العبارات غير المعروفة تُظهر رسالة صريحة «غير موجودة في كتاب العبارات».")
            bullet("عند نجاح ترجمة النص المكتوب يُستبدل النص المصدر عند المؤشر بالترجمة تلقائيًا. لا تظهر لوحة نتيجة إضافية؛ تظهر الأخطاء فقط مع شارة توضح السبب. أما فقاعة النص المنسوخ فللعرض فقط ولا تُدرج أو تنسخ تلقائيًا.")
            bullet("Backspace يحذف فورًا ويكرر عند الاستمرار بالضغط. مفتاح الكرة الأرضية يستخدم قائمة أوضاع الإدخال في النظام. يمكن إيقاف الردود اللمسية من الإعدادات.")
        }
        .card()
    }

    private var clipboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("أدوات الحافظة", systemImage: "doc.on.clipboard")
                .font(.headline)
            bullet("عند تفعيل لوحة المفاتيح مع «الوصول الكامل»، تُقرأ الحافظة مرة واحدة، وإذا كان النص مؤهلًا يُترجم تلقائيًا وتظهر النتيجة في فقاعة أعلى المفاتيح. لا يُدرج النص أو يُنسخ تلقائيًا؛ الفقاعة للعرض فقط مع زر إغلاق.")
            bullet("مع الوصول الكامل، تتابع لوحة المفاتيح أثناء ظهورها عدّاد تغيّر الحافظة فقط (فحص خفيف كل 0.8 ثانية)، وتقرأ محتواها مرة واحدة عند تغيّره. بدون الوصول الكامل لا تُقرأ الحافظة إطلاقًا.")
            bullet("يُجرَّب النص العربي في الحافظة كعربية فصحى، وغيره بلغته المكتشفة؛ مع الوصول الكامل تُستخدم Google ثم Lingva عند الحاجة أو كتاب العبارات، وبدونه يقتصر على كتاب العبارات للإنجليزية والعربية.")
            bullet("يُتجاهَل النص المنسوخ إذا كان فارغًا أو قصيرًا جدًا أو طويلًا جدًا أو بلا حروف أو يشبه رابطًا أو بريدًا إلكترونيًا أو يطابق لغة الهدف أو سبق اقتراحه. لا يُسجَّل محتوى الحافظة أبدًا.")
        }
        .card()
    }

    private var appTranslationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("الترجمة في تطبيق LingoKey", systemImage: "sparkles")
                .font(.headline)
            bullet("ترجمة Google: ترجمة عامة متعددة اللغات عبر واجهة Google العامة غير الرسمية (بدون مفتاح). تحتاج اتصالًا بالشبكة، ويُرسل النص إلى Google. قد تتوقف الواجهة دون إشعار. في لوحة المفاتيح لا تعمل إلا مع الوصول الكامل.")
            bullet("ترجمة Lingva: بديل مجاني مفتوح المصدر يُجرَّب تلقائيًا إذا فشلت Google (مثل خطأ 429). يعتمد على نسخة عامة قد تكون بطيئة أو متوقفة، والنص يُرسل إليها أيضًا.")
            bullet("ترجمة Apple (iOS 18+): ترجمة عامة عبر إطار الترجمة النظامي من Apple. تعمل داخل التطبيق على الأجهزة الفعلية، وليس في المحاكي. يُتحقق من توفر الزوج مباشرةً عبر LanguageAvailability؛ وإذا احتاج iOS بيانات اللغة، يعرض التنزيل عند بدء جلسة الترجمة.")
            bullet("ترجمة Apple تدعم النمط «طبيعي» فقط. الأنماط الأخرى تُرفض صراحةً بدلًا من تجاهلها بصمت.")
            bullet("كتاب العبارات دون اتصال: المجموعة نفسها من العبارات المحددة المضمّنة في لوحة المفاتيح، متاحة للإنجليزية والعربية الفصحى. تدعم النمط «طبيعي» فقط ولا تدّعي ترجمة جمل حرة.")
            bullet("التوجيه التلقائي يفضّل المحرك الأعلى تقييمًا القادر على الزوج والنمط، ويجرّب المحرك التالي عند فشل غير قاتل مع إشعار صريح واسم المحرك الذي أجاب فعلًا؛ ويمكنك فرض محرك من الإعدادات فلا يتراجع إلى غيره.")
        }
        .card()
    }

    private var troubleshootingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("استكشاف الأخطاء", systemImage: "wrench.and.screwdriver")
                .font(.headline)
            bullet("لوحة المفاتيح غير ظاهرة: تأكد من إضافة LingoKey تحت «الإعدادات › عام › لوحة المفاتيح › لوحات المفاتيح»، ثم بدّل بمفتاح الكرة الأرضية.")
            bullet("«غير موجودة في كتاب العبارات»: هذا متوقع لما هو خارج قائمة العبارات المحددة. جرّب عبارة يومية محددة، أو استخدم التطبيق للترجمة العامة عبر Google/Lingva أو ترجمة Apple.")
            bullet("«إطار الترجمة من Apple لا يعمل في محاكي iOS»: يتطلب إطار Apple جهازًا فعليًا. استخدم جهازًا، أو دع الوضع التلقائي يعود إلى كتاب العبارات للإنجليزية/العربية.")
            bullet("«يحتاج iOS إلى تنزيل…»: افتح التطبيق وترجم مرة واحدة واتبع مطالبة التنزيل النظامية للزوج.")
            bullet("زر الحافظة لم يعد موجودًا: الترجمة تلقائية عند تفعيل لوحة المفاتيح مع الوصول الكامل، وتظهر في فقاعة للعرض فقط.")
            bullet("«استبدال» غير ظاهر: بعد الضغط على «ترجمة» يُستبدل النص الأصلي تلقائيًا، ولا تظهر لوحة أزرار إضافية.")
        }
        .card()
    }

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("حدود هذا الإصدار المعروفة", systemImage: "info.circle")
                .font(.headline)
            bullet("ترجمة Google وLingva تستخدمان واجهتين عامتين غير رسميتين وتحتاجان شبكة؛ في لوحة المفاتيح تحتاجان الوصول الكامل. النص المراد ترجمته يُرسل إلى Google أو نسخة Lingva العامة.")
            bullet("ترجمة Apple تعمل في التطبيق على الأجهزة الفعلية فقط؛ لا تعمل في المحاكي ولا داخل لوحة المفاتيح.")
            bullet("العربية الفصحى مدعومة في كتاب العبارات ومحركات الشبكة؛ اللهجة العراقية لم تعد خيارًا في هذا الإصدار.")
            bullet("واجهة التطبيق بالعربية، وتُعرض المحتويات المترجمة من اليمين إلى اليسار عندما تكون العربية هي الهدف.")
            bullet("السجل المحفوظ من لوحة المفاتيح يتطلب الوصول الكامل ويستخدم حاوية مجموعة التطبيقات المشتركة. سجل التطبيق يُخزَّن دائمًا على الجهاز بواسطة التطبيق.")
            bullet("حقوق النشر: © 2026 حسين علي الجبوري (Hussein Ali Al-Jabouri).")
        }
        .card()
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Brand.accent, in: Circle())
            Text(text)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Brand.accent)
            Text(text)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
