import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var cacheMessage: String?

    var body: some View {
        List {
            Section {
                Picker("Preferred engine", selection: preferredEngineBinding) {
                    Text("Automatic (recommended)").tag("__auto__")
                    ForEach(Array(model.registry.engines.enumerated()), id: \.offset) { _, engine in
                        Text(engine.displayName).tag(engine.id)
                    }
                }

                Button {
                    Task {
                        await model.clearTranslationCache()
                        cacheMessage = "In-memory translation cache cleared."
                    }
                } label: {
                    Label("Clear translation cache", systemImage: "arrow.triangle.2.circlepath")
                }

                if let cacheMessage {
                    Text(cacheMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Translation engine")
            } footer: {
                Text("Automatic chooses Apple Translation when it can genuinely handle the pair and tone, and otherwise uses the offline phrasebook where it covers the pair. Forcing a single engine makes failures explicit: for example, free-form text fails in the phrasebook with \"not in the offline phrasebook\" instead of silently switching engines.")
            }

            Section {
                Toggle("Save history on this device", isOn: historyBinding)
            } header: {
                Text("History")
            } footer: {
                Text("Off by default. When on, translations you explicitly run are saved locally (up to \(TranslationLimits.historyLimit) entries) so you can review them in Library. Turning this off stops new saves; existing entries stay until you clear them. Nothing is uploaded.")
            }

            Section {
                Toggle("Offer to translate copied text", isOn: clipboardBinding)
                Toggle("Haptic feedback", isOn: hapticsBinding)
            } header: {
                Text("LingoKey keyboard")
            } footer: {
                Text("Clipboard suggestions are off by default. When on and Full Access is allowed, the keyboard reads the clipboard only as it becomes active, to show a small \"Translate copied text?\" suggestion. It never monitors the clipboard in the background, never translates or inserts without your tap, and never logs clipboard contents. Haptic feedback applies to keyboard keys. Typing and offline phrasebook translation work without Full Access.")
            }

            Section("Learn & support") {
                NavigationLink {
                    PrivacyView()
                } label: {
                    Label("Privacy & Data", systemImage: "lock.shield")
                }
                NavigationLink {
                    HelpView()
                } label: {
                    Label("Help & Setup", systemImage: "questionmark.circle")
                }
                Button {
                    model.replayOnboarding()
                } label: {
                    Label("Show welcome screen again", systemImage: "sparkles")
                }
            }

            Section {
                LabeledContent("Version", value: appVersion)
                LabeledContent("Price", value: "Free")
                LabeledContent("Accounts", value: "None")
                LabeledContent("Ads & analytics", value: "None")
                LabeledContent("In-app purchases", value: "None")
                LabeledContent("LingoKey servers", value: "None")
            } header: {
                Text("About")
            } footer: {
                Text("LingoKey is a free, offline-first, user-initiated translation keyboard. It does not bundle a neural machine-translation model; see Help & Setup for exactly what each translation path does.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScreenBackground())
        .navigationTitle("Settings")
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

    private var hapticsBinding: Binding<Bool> {
        Binding(
            get: { model.settings.hapticsEnabled },
            set: { newValue in
                model.updateSettings { $0.hapticsEnabled = newValue }
            }
        )
    }
}
