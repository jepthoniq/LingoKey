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
                        Text("Get started")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(Brand.accentDeep)
                    .controlSize(.large)

                    Text("Free · No accounts · No analytics · No ads")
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
            Text("Type in English and Arabic.\nTranslate only when you ask.")
                .font(.title3.weight(.medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.top, 12)
    }

    private var honestCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Honest by design", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(Brand.accent)
            Text("LingoKey does not bundle a neural machine-translation model. The keyboard translates exact phrases from its bundled offline phrasebook. For free-form sentences, the LingoKey app uses Apple's system Translation framework on supported physical devices (iOS 18+).")
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Iraqi Arabic entries are experimental and have not been validated by native speakers.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var featureGrid: some View {
        VStack(spacing: 12) {
            featureRow(icon: "keyboard", title: "English & Arabic keyboards",
                       detail: "Full letter layouts, numbers and symbols, Arabic diacritics, shift/caps, and fast backspace repeat.")
            featureRow(icon: "book.closed.fill", title: "Offline phrasebook",
                       detail: "Works inside the keyboard without Full Access for the exact phrases it ships with.")
            featureRow(icon: "lock.shield.fill", title: "Private defaults",
                       detail: "No keystroke collection, no logging of what you type, and history is off until you turn it on.")
            featureRow(icon: "hand.raised.fill", title: "You start every translation",
                       detail: "Clipboard suggestions are optional and off by default. Nothing is translated automatically.")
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
            Text("Set up the keyboard")
                .font(.headline)
            setupStep(number: 1, text: "Open Settings › General › Keyboard › Keyboards › Add New Keyboard and choose LingoKey.")
            setupStep(number: 2, text: "Allow Full Access only if you want clipboard suggestions or shared history from the keyboard. Typing and phrasebook translation work without it.")
            setupStep(number: 3, text: "In any app, switch to LingoKey, type a phrase, then tap Translate.")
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
