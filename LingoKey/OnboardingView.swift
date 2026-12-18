import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    var body: some View {
        ZStack {
            Brand.heroGradient
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    header
                    honestCard
                    featureGrid
                    setupCard
                    Button(action: onFinish) {
                        Text("لنبدأ")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(Brand.accentDeep)
                    .controlSize(.large)

                    Text("مجاني · بلا حسابات · بلا تحليلات · بلا إعلانات")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.bottom, 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 28)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.white.opacity(0.16))
                    .frame(width: 88, height: 88)
                Image(systemName: "character.bubble.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text("LingoKey")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("اكتب بالإنجليزية والعربية.\nوترجم فقط عندما تطلب.")
                .font(.title3.weight(.medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.top, 12)
    }

    private var honestCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("صادق بالتصميم", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(Brand.accent)
            Text("لا يضمّن LingoKey نموذج ترجمة عصبيًا. تترجم لوحة المفاتيح عبارات محددة من كتاب العبارات المضمّن دون اتصال. للجمل الحرة، يستخدم تطبيق LingoKey إطار الترجمة النظامي من Apple على الأجهزة الفعلية المدعومة (iOS 18+).")
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text("إدخالات العربية العراقية تجريبية ولم يتحقق منها متحدثون أصليون.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var featureGrid: some View {
        VStack(spacing: 12) {
            featureRow(icon: "keyboard", title: "لوحات مفاتيح إنجليزية وعربية",
                       detail: "تخطيطات حروف كاملة، أرقام ورموز، حركات عربية، Shift وقفل أحرف، وحذف متكرر سريع.")
            featureRow(icon: "book.closed.fill", title: "كتاب عبارات دون اتصال",
                       detail: "يعمل داخل لوحة المفاتيح دون وصول كامل للعبارات المحددة التي يشحنها.")
            featureRow(icon: "lock.shield.fill", title: "إعدادات خصوصية افتراضية",
                       detail: "لا جمع لضغطات المفاتيح، ولا تسجيل لما تكتبه، والسجل متوقف حتى تفعّله.")
            featureRow(icon: "hand.raised.fill", title: "أنت تبدأ كل ترجمة",
                       detail: "اقتراحات الحافظة اختيارية ومتوقفة افتراضيًا. لا شيء يُترجم تلقائيًا.")
        }
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Brand.accent)
                .frame(width: 34, height: 34)
                .background(Brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("إعداد لوحة المفاتيح")
                .font(.headline)
            setupStep(number: 1, text: "افتح «الإعدادات › عام › لوحة المفاتيح › لوحات المفاتيح › إضافة لوحة مفاتيح جديدة» واختر LingoKey.")
            setupStep(number: 2, text: "فعّل «السماح بالوصول الكامل» فقط إذا أردت اقتراحات الحافظة أو السجل المشترك من لوحة المفاتيح. الكتابة والترجمة من كتاب العبارات تعملان دونه.")
            setupStep(number: 3, text: "في أي تطبيق، بدّل إلى LingoKey واكتب عبارة ثم اضغط «ترجمة».")
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func setupStep(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Brand.accent, in: Circle())
            Text(text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
