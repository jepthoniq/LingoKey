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
        .navigationTitle("Help & Setup")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var settingsURL: URL? {
        URL(string: UIApplication.openSettingsURLString)
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Set up the LingoKey keyboard", systemImage: "keyboard")
                .font(.headline)
            step(1, "Open the iOS Settings app › General › Keyboard › Keyboards › Add New Keyboard…")
            step(2, "Choose LingoKey. Then tap LingoKey in the Keyboards list.")
            step(3, "Turn on Allow Full Access only if you want clipboard suggestions or keyboard-to-app shared history. Typing and phrasebook translation work without it.")
            step(4, "In any app, tap the text field, then switch keyboards with the globe key until LingoKey appears.")
            Button {
                if let settingsURL {
                    openURL(settingsURL)
                }
            } label: {
                Label("Open LingoKey settings in iOS Settings", systemImage: "gear")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            Text("The button opens this app's page in Settings. Keyboard setup itself lives under General › Keyboard.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    private var keyboardUsageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Using the keyboard", systemImage: "character.cursor.ibeam")
                .font(.headline)
            bullet("Type in English or Arabic. Switch layouts with the EN / ع key. English has shift and double-tap caps lock. Arabic shift opens the diacritics and hamza page. The 123 / #+= / ABC key cycles numbers and symbols.")
            bullet("Tap Translate to translate the text immediately before the cursor (up to \(TranslationLimits.maxKeyboardContextCharacters) characters of context, trimmed of trailing spaces). The keyboard only uses the bundled offline phrasebook.")
            bullet("The phrasebook covers English, Modern Standard Arabic, and experimental Iraqi Arabic. It translates exact curated phrases only: it never translates word-by-word and never invents a result. Phrases it doesn't know show an explicit \"not in the offline phrasebook\" message.")
            bullet("Result actions: Insert places the translation at the cursor. Copy copies it without changing your text. Replace removes the source text at the cursor and inserts the translation, but only when the source is \(TranslationLimits.maxReplaceCharacters) characters or fewer and still matches what was translated.")
            bullet("Backspace deletes immediately and repeats while held. The globe key uses the system input-mode list. Haptic feedback can be turned off in Settings.")
        }
        .card()
    }

    private var clipboardCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Clipboard tools", systemImage: "doc.on.clipboard")
                .font(.headline)
            bullet("Clipboard suggestions are off by default. If you turn them on and allow Full Access, the keyboard reads the clipboard once when it becomes active. If the copied text looks like plausible foreign-language text, a compact \"Translate copied text?\" banner appears. Nothing happens until you tap Translate or Dismiss.")
            bullet("The toolbar clipboard button reads the clipboard only when you tap it. It auto-detects the source language using Apple's NaturalLanguage framework, then looks the text up in the phrasebook.")
            bullet("Arabic-script clipboard text is tried first as Modern Standard Arabic. If no exact Modern Standard Arabic phrase matches, the clipboard translator tries the experimental Iraqi Arabic phrase set and labels the result as experimental.")
            bullet("Copied text that is empty, too short, too long, has no letters, looks like a URL or email address, matches the target language, or was already suggested is ignored. Clipboard contents are never logged.")
            bullet("Without Full Access, clipboard actions show a message explaining that Full Access is needed.")
        }
        .card()
    }

    private var appTranslationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Translation in the LingoKey app", systemImage: "sparkles")
                .font(.headline)
            bullet("Apple Translation (iOS 18+): general-purpose translation through Apple's system Translation framework. It runs inside the app on physical devices, not in the Simulator. Pair availability is checked live with LanguageAvailability; if iOS needs language data, iOS offers the download when the translation session starts.")
            bullet("Apple Translation supports only the Natural tone. Other tones are rejected explicitly instead of being silently ignored.")
            bullet("Offline Phrasebook: the same bundled exact-phrase dataset as the keyboard, available for English, Modern Standard Arabic, and experimental Iraqi Arabic. It only supports Natural tone and never pretends to translate arbitrary sentences.")
            bullet("Automatic routing prefers a general engine that can handle the pair and tone, then the phrasebook when Apple Translation is unavailable (for example in the Simulator). You can force an engine in Settings to see explicit errors for unsupported requests.")
            bullet("Iraqi Arabic is experimental: the phrasebook includes a small number of Iraqi phrases but they have not been validated by native speakers. Auto-detect never chooses Iraqi Arabic.")
        }
        .card()
    }

    private var troubleshootingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Troubleshooting", systemImage: "wrench.and.screwdriver")
                .font(.headline)
            bullet("Keyboard missing: make sure LingoKey was added under Settings › General › Keyboard › Keyboards, then switch with the globe key.")
            bullet("\"Not in the offline phrasebook\": that's expected for anything outside the curated exact-phrase list. Try an exact everyday phrase, or use the LingoKey app for free-form text with Apple Translation.")
            bullet("\"Apple Translation does not run in the iOS Simulator\": Apple's framework requires a physical device. Use a device, or let Automatic fall back to the phrasebook for English/Arabic.")
            bullet("\"Apple Translation needs to download…\": open the app, translate once, and follow iOS's system download prompt for the pair.")
            bullet("Clipboard button says Full Access is needed: enable Allow Full Access for LingoKey in iOS Settings › General › Keyboard › Keyboards › LingoKey.")
            bullet("Replace doesn't appear: Replace is only offered for typed translations of \(TranslationLimits.maxReplaceCharacters) characters or fewer when the same source text is still right before the cursor.")
        }
        .card()
    }

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Known limits of this build", systemImage: "info.circle")
                .font(.headline)
            bullet("No neural machine-translation weights are bundled or downloaded. The keyboard is phrasebook-only; general translation depends on Apple's system framework in the app.")
            bullet("The keyboard extension cannot use Apple Translation on iOS 18–25, so it cannot translate free-form sentences.")
            bullet("Iraqi Arabic is experimental and not native-speaker validated.")
            bullet("The app interface is English; translated content renders right-to-left when Arabic is the target.")
            bullet("History saved from the keyboard requires Full Access and uses the shared App Group container. App history is always stored on device by the app.")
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
