import SwiftUI

struct ModelsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var engineRoutes: [EngineRoute] = []
    @State private var isRefreshing = false

    private var activePair: LanguagePair {
        let storedSource = TranslationLanguage.language(for: model.settings.sourceLanguageID)?.id ?? "en"
        let storedTarget = TranslationLanguage.language(for: model.settings.targetLanguageID)?.id ?? "ar"
        let source = storedSource == storedTarget ? "en" : storedSource
        let target = storedTarget == source ? "ar" : storedTarget
        return LanguagePair(sourceID: source, targetID: target)
    }

    private var routeKey: String {
        "\(model.settings.sourceLanguageID)|\(model.settings.targetLanguageID)|\(model.settings.style.rawValue)"
    }

    var body: some View {
        List {
            Section {
                ForEach(model.packs) { pack in
                    packRow(pack)
                }
            } header: {
                Text("Bundled packs")
            } footer: {
                Text("The phrasebook dataset is project-authored and released under CC0-1.0. It is bundled inside both the app and keyboard extension, so the keyboard can translate known exact phrases offline without Full Access or downloads.")
            }

            Section {
                ForEach(Array(model.registry.engines.enumerated()), id: \.offset) { _, engine in
                    EngineStatusCard(
                        engine: engine,
                        route: engineRoutes.first { $0.engineID == engine.id },
                        pair: activePair,
                        tone: model.settings.style
                    )
                }
            } header: {
                Text("Translation engines for \(model.displayName(for: activePair.sourceID)) → \(model.displayName(for: activePair.targetID))")
            } footer: {
                Text("Status is queried live: capabilities come from each engine and Apple's LanguageAvailability. Apple Translation runs only inside the host app's translation task and is not available in the keyboard extension or Simulator. Supported styles are listed per engine; unsupported tones are rejected with an explicit message.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("No downloadable neural model packs in this build", systemImage: "tray")
                        .font(.subheadline.weight(.semibold))
                    Text("LingoKey does not ship or fetch unvetted model weights. The pack manager supports install, progress, cancel, retry, storage accounting, and removal for a future license-reviewed pack, but no download URL is configured and no fake download controls are shown.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Downloadable model packs")
            } footer: {
                Text("Apple Translation language pairs are managed by iOS, not by a LingoKey server. When a pair needs a download, iOS offers it through the system translation session.")
            }

            Section("Memory and storage") {
                LabeledContent("Translation cache", value: "Up to 16 results, in memory only")
                LabeledContent("Cache clearing", value: "On memory warning or in Settings")
                LabeledContent("System translation resources", value: "Managed by iOS")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(ScreenBackground())
        .navigationTitle("Models & Packs")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await refreshAll() }
                } label: {
                    if isRefreshing {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(isRefreshing)
                .accessibilityLabel("Refresh engine status")
            }
        }
        .task(id: routeKey) {
            await loadRoutes()
        }
        .refreshable {
            await refreshAll()
        }
    }

    private func loadRoutes() async {
        let pair = activePair
        let style = model.settings.style
        engineRoutes = await model.registry.routes(for: pair, style: style, preferredEngineID: nil)
    }

    private func refreshAll() async {
        isRefreshing = true
        await model.bootstrap()
        await loadRoutes()
        isRefreshing = false
    }

    @ViewBuilder
    private func packRow(_ pack: ModelPack) -> some View {
        let state = model.modelStates[pack.id] ?? (pack.isBundled ? .installed : .notInstalled)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "book.closed.fill")
                .font(.title3)
                .foregroundStyle(Brand.accent)
                .frame(width: 34, height: 34)
                .background(Brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(pack.name)
                        .font(.subheadline.weight(.semibold))
                    if pack.isBundled {
                        Text("BUNDLED")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Brand.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Brand.accent.opacity(0.12), in: Capsule())
                    }
                }
                Text(pack.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("License: \(pack.licenseName) · \(Brand.formatBytes(pack.byteSize)) · v1.0.0 dataset")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                HStack(spacing: 5) {
                    Image(systemName: state == .installed ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(state == .installed ? Color.green : Color.secondary)
                    Text(packStateLabel(state))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func packStateLabel(_ state: ModelPackState) -> String {
        switch state {
        case .notInstalled:
            return "Not installed"
        case .downloading(let progress):
            return "Downloading \(Int((progress * 100).rounded()))%"
        case .installed:
            return "Installed and active"
        case .failed(let message):
            return "Failed: \(message)"
        }
    }
}

private struct EngineStatusCard: View {
    let engine: any TranslationEngine
    let route: EngineRoute?
    let pair: LanguagePair
    let tone: TranslationStyle

    private var kindLabel: String {
        switch engine.kind {
        case .system:
            return "System framework"
        case .phrasebook:
            return "Bundled phrasebook"
        case .neuralModel:
            return "Neural model pack"
        }
    }

    private var statusText: String {
        guard let route else { return "Status has not been queried yet." }
        if !route.supportsPair {
            return "Does not claim support for this pair."
        }
        if case .ready = route.availability, !route.supportsStyle {
            return "Pair supported, but \(tone.displayName) tone is not."
        }
        return Brand.availabilityLabel(route.availability)
    }

    private var statusColor: Color {
        guard let route else { return .secondary }
        if !route.supportsPair { return .secondary }
        if case .ready = route.availability, !route.supportsStyle { return .orange }
        return Brand.availabilityColor(route.availability)
    }

    private var pairLabel: String {
        let source = TranslationLanguage.language(for: pair.sourceID)?.englishName ?? pair.sourceID
        let target = TranslationLanguage.language(for: pair.targetID)?.englishName ?? pair.targetID
        return "\(source) → \(target)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.displayName)
                        .font(.subheadline.weight(.semibold))
                    Text("\(kindLabel) · \(engine.id)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                if let route {
                    QualityBadge(quality: route.capabilities.quality)
                }
            }

            Text(engine.engineDescription)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text("For \(pairLabel): \(statusText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(statusColor)
                        .fixedSize(horizontal: false, vertical: true)
                    if let route {
                        Text("Styles: \(styleList(route.capabilities.supportedStyles)) · Keyboard extension: \(route.capabilities.isKeyboardUsable ? "yes" : "no")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(route.capabilities.notes)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func styleList(_ styles: Set<TranslationStyle>) -> String {
        let ordered = TranslationStyle.allCases.filter { styles.contains($0) }.map(\.displayName)
        return ordered.isEmpty ? "none" : ordered.joined(separator: ", ")
    }
}
