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
            step(3, "فعّل «السماح بالوصول الكامل» فقط إذا أردت اقتراحات الحافظة أو السجل المشترك بين لوحة المفاتيح والتطبيق. الكتابة والترجمة من كتاب العبارات تعملان دونه.")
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
            bullet("اضغط «ترجمة» لترجمة النص الذي يسبق المؤشر مباشرةً (حتى \(TranslationLimits.maxKeyboardContextCharacters) حرفًا من السياق، بعد إزالة المسافات اللاحقة). تستخدم لوحة المفاتيح كتاب العبارات المضمّن دون اتصال فقط. بعد نجاح الترجمة، يُستبدل النص المصدر بالترجمة تلقائيًا، ويمكنك التراجع من اللوحة.")
            bullet("يغطي كتاب العبارات الإنجليزية والعربية الفصحى والعربية العراقية التجريبية. يترجم العبارات المحددة المُختارة فقط: لا يترجم كلمة بكلمة ولا يختلق نتيجة. العبارات غير المعروفة تُظهر رسالة صريحة «غير موجودة في كتاب العبارات».")
            bullet("إجراءات النتيجة: «إدراج» يضع الترجمة عند المؤشر. «نسخ» ينسخها دون تغيير نصك. «استبدال» يحذف النص المصدر عند المؤشر ويُدرج الترجمة، لكن فقط عندما يكون المصدر \(TranslationLimits.maxReplaceCharacters) حرفًا أو أقل ولا يزال مطابقًا لما تُرجم.")
            bullet("Backspace يحذف فورًا ويكرر عند الاستمرار بالضغط. مفتاح الكرة الأرضية يستخدم قائمة أوضاع الإدخال في النظام. يمكن إيقاف الردود اللمسية من الإعدادات.")
        }
        .card()
    }

    private var clipboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("أدوات الحافظة", systemImage: "doc.on.clipboard")
                .font(.headline)
            bullet("اقتراحات الحافظة متوقفة افتراضيًا. إذا فعّلتها وسمحت بالوصول الكامل، تقرأ لوحة المفاتيح الحافظة مرة واحدة عند تفعيلها. إذا بدا النص المنسوخ نصًا أجنبيًا معقولًا، يظهر شريط مختصر «ترجمة النص المنسوخ؟». لا يحدث شيء حتى تضغط «ترجمة» أو «تجاهل».")
            bullet("إذا لم تتشارك لوحة المفاتيح إعدادات التطبيق (مثل تثبيت بحساب مجاني دون App Groups)، اضغط مطولًا على زر الحافظة في لوحة المفاتيح لتشغيل اقتراح ترجمة النص المنسوخ أو إيقافه محليًا.")
            bullet("عند تفعيل الاقتراح، يُفحص محتوى الحافظة عند ظهور لوحة المفاتيح، وقد يُعاد الفحص عند تغيّر الحافظة أثناء ظهورها إذا سمح iOS بذلك. لا تتم الترجمة أو الإدراج تلقائيًا؛ الاقتراح ينتظر ضغطتك.")
            bullet("زر الحافظة في الشريط يقرأ الحافظة فقط عند ضغطه. يكتشف لغة المصدر تلقائيًا باستخدام إطار NaturalLanguage من Apple، ثم يبحث عن النص في كتاب العبارات.")
            bullet("يُجرَّب النص العربي في الحافظة أولًا كعربية فصحى. إذا لم تطابق أي عبارة فصحى محددة، يجرّب مترجم الحافظة مجموعة العربية العراقية التجريبية ويوسم النتيجة كتجريبية.")
            bullet("يُتجاهَل النص المنسوخ إذا كان فارغًا أو قصيرًا جدًا أو طويلًا جدًا أو بلا حروف أو يشبه رابطًا أو بريدًا إلكترونيًا أو يطابق لغة الهدف أو سبق اقتراحه. لا يُسجَّل محتوى الحافظة أبدًا.")
            bullet("دون الوصول الكامل، تعرض إجراءات الحافظة رسالة توضح أن الوصول الكامل مطلوب.")
        }
        .card()
    }

    private var appTranslationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("الترجمة في تطبيق LingoKey", systemImage: "sparkles")
                .font(.headline)
            bullet("ترجمة Apple (iOS 18+): ترجمة عامة عبر إطار الترجمة النظامي من Apple. تعمل داخل التطبيق على الأجهزة الفعلية، وليس في المحاكي. يُتحقق من توفر الزوج مباشرةً عبر LanguageAvailability؛ وإذا احتاج iOS بيانات اللغة، يعرض التنزيل عند بدء جلسة الترجمة.")
            bullet("ترجمة Apple تدعم النمط «طبيعي» فقط. الأنماط الأخرى تُرفض صراحةً بدلًا من تجاهلها بصمت.")
            bullet("كتاب العبارات دون اتصال: المجموعة نفسها من العبارات المحددة المضمّنة في لوحة المفاتيح، متاحة للإنجليزية والعربية الفصحى والعربية العراقية التجريبية. تدعم النمط «طبيعي» فقط ولا تدّعي ترجمة جمل حرة.")
            bullet("التوجيه التلقائي يفضّل محركًا عامًا يستطيع معالجة الزوج والنمط، ثم كتاب العبارات عندما تكون ترجمة Apple غير متاحة (مثلًا في المحاكي). يمكنك فرض محرك من الإعدادات لرؤية أخطاء صريحة للطلبات غير المدعومة.")
            bullet("العربية العراقية تجريبية: يتضمن كتاب العبارات عددًا صغيرًا من العبارات العراقية لكنها لم يتحقق منها متحدثون أصليون. الكشف التلقائي لا يختار العربية العراقية أبدًا.")
        }
        .card()
    }

    private var troubleshootingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("استكشاف الأخطاء", systemImage: "wrench.and.screwdriver")
                .font(.headline)
            bullet("لوحة المفاتيح غير ظاهرة: تأكد من إضافة LingoKey تحت «الإعدادات › عام › لوحة المفاتيح › لوحات المفاتيح»، ثم بدّل بمفتاح الكرة الأرضية.")
            bullet("«غير موجودة في كتاب العبارات»: هذا متوقع لما هو خارج قائمة العبارات المحددة. جرّب عبارة يومية محددة، أو استخدم تطبيق LingoKey للنص الحر مع ترجمة Apple.")
            bullet("«إطار الترجمة من Apple لا يعمل في محاكي iOS»: يتطلب إطار Apple جهازًا فعليًا. استخدم جهازًا، أو دع الوضع التلقائي يعود إلى كتاب العبارات للإنجليزية/العربية.")
            bullet("«يحتاج iOS إلى تنزيل…»: افتح التطبيق وترجم مرة واحدة واتبع مطالبة التنزيل النظامية للزوج.")
            bullet("زر الحافظة يقول إن الوصول الكامل مطلوب: فعّل «السماح بالوصول الكامل» لـ LingoKey من «إعدادات iOS › عام › لوحة المفاتيح › لوحات المفاتيح › LingoKey».")
            bullet("«استبدال» غير ظاهر: يُعرض الاستبدال فقط لترجمات مكتوبة من \(TranslationLimits.maxReplaceCharacters) حرفًا أو أقل وعندما يكون النص المصدر نفسه لا يزال قبل المؤشر مباشرةً.")
        }
        .card()
    }

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("حدود هذا الإصدار المعروفة", systemImage: "info.circle")
                .font(.headline)
            bullet("لا تُضمَّن أو تُنزَّل أوزان ترجمة عصبية. لوحة المفاتيح تعتمد على كتاب العبارات فقط؛ أما الترجمة العامة فتعتمد على الإطار النظامي من Apple في التطبيق.")
            bullet("لا تستطيع إضافة لوحة المفاتيح استخدام ترجمة Apple على iOS 18–25، لذا لا يمكنها ترجمة الجمل الحرة.")
            bullet("العربية العراقية تجريبية ولم يتحقق منها متحدثون أصليون.")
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
