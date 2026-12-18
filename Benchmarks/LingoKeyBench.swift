import Foundation
import LingoKeyCore

/// Reproducible microbenchmarks for the platform-independent core.
///
/// Run from the package root (Linux/macOS):
///     swift run -c release LingoKeyBench
///
/// These numbers describe pure algorithm/engine cost on the machine that runs
/// them. They are NOT iOS device or keyboard UI latency measurements.
@main
struct LingoKeyBench {
    static func main() async throws {
        let dataset = try PhrasebookDataset.bundled()
        let engine = OfflinePhrasebookEngine(dataset: dataset)
        let phrasebookBytes = PhrasebookDataset.bundledByteSize() ?? 0
        print("LingoKey core microbenchmarks")
        print("Phrasebook: \(dataset.entries.count) entries, \(phrasebookBytes) bytes on disk")

        await measure("KeyboardLayoutProvider.layout en letters", iterations: 20_000) {
            _ = KeyboardLayoutProvider.layout(language: .english, page: .letters, needsGlobe: true, shifted: false)
        }
        await measure("KeyboardLayoutProvider.layout en letters shifted", iterations: 20_000) {
            _ = KeyboardLayoutProvider.layout(language: .english, page: .letters, needsGlobe: true, shifted: true)
        }
        await measure("KeyboardLayoutProvider.layout en numbers", iterations: 20_000) {
            _ = KeyboardLayoutProvider.layout(language: .english, page: .numbers, needsGlobe: true)
        }
        await measure("KeyboardLayoutProvider.layout ar letters (RTL rows)", iterations: 20_000) {
            _ = KeyboardLayoutProvider.layout(language: .arabic, page: .letters, needsGlobe: true)
        }
        await measure("KeyboardLayoutProvider.layout ar diacritics (RTL rows)", iterations: 20_000) {
            _ = KeyboardLayoutProvider.layout(language: .arabic, page: .arabicDiacritics, needsGlobe: true)
        }
        await measure("KeyboardLayoutProvider.layout ar numbers", iterations: 20_000) {
            _ = KeyboardLayoutProvider.layout(language: .arabic, page: .numbers, needsGlobe: true)
        }

        let arabicDiacritized = "\u{645}\u{64E}\u{631}\u{652}\u{62D}\u{64E}\u{628}\u{64B}\u{627}"
        await measure("TextUtilities.normalizedForLookup (English word)", iterations: 50_000) {
            _ = TextUtilities.normalizedForLookup("Hello")
        }
        await measure("TextUtilities.normalizedForLookup (Arabic with harakat)", iterations: 50_000) {
            _ = TextUtilities.normalizedForLookup(arabicDiacritized)
        }

        let clipboardSample = String(repeating: "Please translate this copied sentence. ", count: 6)
        let clipboardFingerprint = LocalFingerprint.fingerprint(clipboardSample)
        await measure("LocalFingerprint.fingerprint (222 chars)", iterations: 20_000) {
            _ = LocalFingerprint.fingerprint(clipboardSample)
        }
        let policy = ClipboardSuggestionPolicy()
        await measure("ClipboardSuggestionPolicy.evaluate (suggest path)", iterations: 20_000) {
            _ = policy.evaluate(
                text: "Please translate this copied sentence.",
                targetLanguageID: "ar",
                detectedLanguageID: "en",
                isPairSupported: true,
                fingerprint: clipboardFingerprint,
                lastHandledFingerprint: nil
            )
        }

        let longContext = String(repeating: "word ", count: 100) + "Where is the airport?"
        await measure("KeyboardTextExtractor.extractSource (500-char context)", iterations: 20_000) {
            _ = KeyboardTextExtractor.extractSource(beforeContext: longContext)
        }

        let helloEntry = dataset.entries.first { $0.texts["en"] == "Hello" }
        let helloArabic = helloEntry?.texts["ar"] ?? ""
        let hitRequest = EngineTranslationRequest(
            requestID: UUID(),
            text: "Hello",
            sourceLanguageID: "en",
            targetLanguageID: "ar",
            style: .natural
        )
        await measure("OfflinePhrasebookEngine.translate en->ar exact hit", iterations: 20_000) {
            _ = try? await engine.translate(hitRequest)
        }
        if !helloArabic.isEmpty {
            let reverseRequest = EngineTranslationRequest(
                requestID: UUID(),
                text: helloArabic,
                sourceLanguageID: "ar",
                targetLanguageID: "en",
                style: .natural
            )
            await measure("OfflinePhrasebookEngine.translate ar->en exact hit", iterations: 20_000) {
                _ = try? await engine.translate(reverseRequest)
            }
        }
        let missRequest = EngineTranslationRequest(
            requestID: UUID(),
            text: "This sentence is intentionally not part of the phrasebook.",
            sourceLanguageID: "en",
            targetLanguageID: "ar",
            style: .natural
        )
        await measure("OfflinePhrasebookEngine.translate miss (phraseNotFound)", iterations: 20_000) {
            do {
                _ = try await engine.translate(missRequest)
            } catch {
                // Expected phraseNotFound; counted as the miss path.
            }
        }

        let detector = HeuristicLanguageDetector()
        await measure("HeuristicLanguageDetector.detect (English question)", iterations: 10_000) {
            _ = await detector.detect("Where is the airport?")
        }

        // End-to-end TranslationManager path (actor routing + scoring + engine
        // lookup) cycling through more entries than the 16-item cache holds so
        // each call exercises the cache-miss path.
        var seenKeys = Set<String>()
        var cycleRequests: [TranslationRequest] = []
        for entry in dataset.entries {
            guard let source = entry.texts["en"],
                  let target = entry.texts["ar"],
                  !target.isEmpty else { continue }
            let key = TextUtilities.normalizedForLookup(source)
            if seenKeys.insert(key).inserted {
                cycleRequests.append(
                    TranslationRequest(
                        text: source,
                        sourceLanguageID: "en",
                        targetLanguageID: "ar",
                        style: .natural,
                        preferredEngineID: OfflinePhrasebookEngine.engineID
                    )
                )
            }
        }
        if !cycleRequests.isEmpty {
            let manager = TranslationManager(
                registry: EngineRegistry(engines: [OfflinePhrasebookEngine(dataset: dataset)]),
                detector: HeuristicLanguageDetector()
            )
            var cursor = 0
            await measure(
                "TranslationManager.translate en->ar (cache-miss cycle, \(cycleRequests.count) phrases)",
                iterations: 2_000
            ) {
                let request = cycleRequests[cursor % cycleRequests.count]
                cursor += 1
                _ = try? await manager.translate(request)
            }
        }
    }

    private static func measure(
        _ label: String,
        iterations: Int,
        rounds: Int = 5,
        _ body: () async throws -> Void
    ) async rethrows {
        let warmup = max(1, iterations / 20)
        for _ in 0..<warmup {
            try await body()
        }
        var totalNanoseconds = 0.0
        var bestNanoseconds = Double.infinity
        for _ in 0..<rounds {
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<iterations {
                try await body()
            }
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start)
            totalNanoseconds += elapsed
            bestNanoseconds = min(bestNanoseconds, elapsed)
        }
        let meanMicroseconds = totalNanoseconds / Double(rounds * iterations) / 1_000.0
        let bestMicroseconds = bestNanoseconds / Double(iterations) / 1_000.0
        let padded = label.padding(toLength: 66, withPad: " ", startingAt: 0)
        print(
            padded
                + String(
                    format: " mean %8.3f us/op  best %8.3f us/op  (%d ops x %d rounds)",
                    meanMicroseconds,
                    bestMicroseconds,
                    iterations,
                    rounds
                )
        )
    }
}
