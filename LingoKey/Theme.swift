import SwiftUI
import UIKit

enum Brand {
    static let accent = Color(red: 0.04, green: 0.47, blue: 0.42)
    static let accentDeep = Color(red: 0.05, green: 0.30, blue: 0.42)
    static let warm = Color(red: 0.93, green: 0.55, blue: 0.24)

    static let heroGradient = LinearGradient(
        colors: [accentDeep, accent],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func qualityLabel(_ quality: TranslationQuality) -> String {
        switch quality {
        case .general:
            return "ترجمة عامة"
        case .phrasebookOnly:
            return "محدودة · عبارات محددة فقط"
        case .experimental:
            return "تجريبية · لهجة غير مُتحقَّق منها"
        }
    }

    static func qualityColor(_ quality: TranslationQuality) -> Color {
        switch quality {
        case .general:
            return .green
        case .phrasebookOnly:
            return .orange
        case .experimental:
            return .purple
        }
    }

    static func noticeText(_ notice: TranslationNotice) -> String {
        switch notice {
        case .phrasebookLimited:
            return "كتاب العبارات دون اتصال: عبارات مُختارة محددة فقط — ليست ترجمة عامة."
        case .iraqiExperimental:
            return "نتيجة من إصدار سابق كان يدعم لهجة عراقية تجريبية."
        case .systemNeedsDownload:
            return "يحتاج iOS إلى تنزيل زوج اللغات هذا. قد يعرض النظام التنزيل عند الترجمة."
        case .detectedApproximately:
            return "تم تخمين لغة المصدر تلقائيًا. اخترها يدويًا إذا بدت النتيجة خاطئة."
        case .systemEngineOnDevice:
            return "هذه النتيجة من إطار الترجمة النظامي."
        case .fallbackEngine:
            return "تعذّر المحرك الأول، فاستُخدم محرك ترجمة بديل. راجع اسم المحرك في النتيجة."
        }
    }

    static func availabilityLabel(_ availability: EngineAvailability) -> String {
        switch availability {
        case .ready:
            return "جاهز"
        case .needsDownload(let reason):
            return "يحتاج تنزيلًا من iOS · \(reason)"
        case .unavailable(let reason):
            return "غير متاح · \(reason)"
        }
    }

    static func availabilityColor(_ availability: EngineAvailability) -> Color {
        switch availability {
        case .ready:
            return .green
        case .needsDownload:
            return .orange
        case .unavailable:
            return .secondary
        }
    }

    static func formatBytes(_ bytes: Int64?) -> String {
        guard let bytes else { return "الحجم غير متاح" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "ar")
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

struct ScreenBackground: View {
    var body: some View {
        Color(uiColor: .systemGroupedBackground)
            .ignoresSafeArea()
    }
}

extension KeyboardAppearanceMode {
    /// SwiftUI color scheme for the app interface, or nil to follow the device.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct QualityBadge: View {
    let quality: TranslationQuality

    var body: some View {
        Text(Brand.qualityLabel(quality))
            .font(.caption.weight(.semibold))
            .foregroundStyle(Brand.qualityColor(quality))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Brand.qualityColor(quality).opacity(0.13), in: Capsule())
    }
}

struct NoticeListView: View {
    let notices: [TranslationNotice]

    var body: some View {
        if !notices.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(notices.enumerated()), id: \.offset) { _, notice in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption)
                            .foregroundStyle(notice == .iraqiExperimental ? Color.purple : Color.orange)
                            .padding(.top, 1)
                        Text(Brand.noticeText(notice))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Renders text with the correct base writing direction and alignment for the
/// language rather than forcing the interface direction onto the content.
struct DirectedText: View {
    let text: String
    let languageID: String

    private var language: TranslationLanguage? {
        TranslationLanguage.language(for: languageID)
    }

    var body: some View {
        let isRTL = language?.direction == .rtl
        Text(text)
            .multilineTextAlignment(isRTL ? .trailing : .leading)
            .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
    }
}

struct LabeledIconButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}

/// Circular flag badge shown next to a language name. Decorative only.
struct LanguageFlag: View {
    let languageID: String
    var size: CGFloat = 22

    var body: some View {
        Group {
            if let assetName = TranslationLanguage.language(for: languageID)?.flagAssetName {
                Image(assetName)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "globe")
                    .font(.system(size: size * 0.55))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(Color(uiColor: .tertiarySystemFill)))
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
