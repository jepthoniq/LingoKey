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
            return "General translation"
        case .phrasebookOnly:
            return "Limited · exact phrases only"
        case .experimental:
            return "Experimental · unverified dialect"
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
            return "Offline phrasebook: exact curated phrases only — not general-purpose translation."
        case .iraqiExperimental:
            return "Iraqi Arabic is experimental and has not been validated by native speakers."
        case .systemNeedsDownload:
            return "iOS needs to download this language pair. The system may present the download when you translate."
        case .detectedApproximately:
            return "The source language was auto-detected. Choose it manually if the result looks wrong."
        case .systemEngineOnDevice:
            return "This result came from the system translation framework."
        }
    }

    static func availabilityLabel(_ availability: EngineAvailability) -> String {
        switch availability {
        case .ready:
            return "Ready"
        case .needsDownload(let reason):
            return "Needs iOS download · \(reason)"
        case .unavailable(let reason):
            return "Unavailable · \(reason)"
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
        guard let bytes else { return "Size unavailable" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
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
