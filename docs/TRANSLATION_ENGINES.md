# Translation Engines

## 1. Honest scope in one table

| Engine ID | Implementation | Available in | Quality label | Style support | Offline? | Real translation today? |
| --- | --- | --- | --- | --- | --- | --- |
| `google.translate` | `GoogleTranslationEngine` | **App and keyboard extension** (keyboard needs Full Access for network) | `general` | `.natural` only | No | Yes, for the catalog languages Google supports, through the public keyless `translate_a/single` endpoint. Text is sent to Google. Not the official paid API; it may change or be blocked. |
| `apple.translation` | `SystemTranslationEngine` + `SystemTranslationCoordinator` | LingoKey **app only**, physical iOS 18+ device | `general` | `.natural` only | No (system-managed) | Yes, for language pairs Apple supports/installs on that device. Availability is queried live per directed pair. Translation is executed only inside SwiftUI's `.translationTask` session. |
| `offline.phrasebook` | `OfflinePhrasebookEngine` | **App and keyboard extension** | `phrasebookOnly` (becomes `experimental` in the manager for any request touching `ar-IQ`) | `.natural` only | Yes | Only for the **84 exact phrases** bundled in `Shared/Core/Resources/phrasebook.json`, across `en`, `ar`, and `ar-IQ` columns. Not free-form. |
| `neuralModel` | — | — | — | — | — | **Not implemented or shipped.** `EngineKind.neuralModel` and `ModelManager` exist only to support adding a future reviewed, licence-cleared pack; no weights, runtime, download URL, or downloader are present. |

The keyboard extension registry contains `GoogleTranslationEngine` and `OfflinePhrasebookEngine`. The Apple engine and coordinator are not compiled into the extension. Without Full Access the keyboard forces the phrasebook; with Full Access the registry can choose Google for normal pairs and the phrasebook for `ar-IQ` or exact offline phrases.

## 2. Engine contract

`TranslationEngine` (`Shared/Core/Translation/TranslationEngine.swift`):

```swift
public protocol TranslationEngine: Sendable {
    var id: String { get }
    var displayName: String { get }
    var kind: EngineKind { get }
    var isOffline: Bool { get }
    var engineDescription: String { get }

    func availability() async -> EngineAvailability
    func availability(for pair: LanguagePair) async -> EngineAvailability
    func capabilities(for pair: LanguagePair) async -> EngineCapabilities
    func translate(_ request: EngineTranslationRequest) async throws -> EngineTranslationOutput
    func cancelAll() async
}
```

Default extensions provide `cancelAll()` as a no-op and `availability(for:)` delegating to `availability()`. Pair-aware engines (Apple system translation) override `availability(for:)`; the registry always asks with the directed pair.

Rules encoded in the design and enforced by the UI/tests:

- Engines must not claim a language/dialect they cannot actually serve; `capabilities(for:)` is pair-aware so support can depend on the pair.
- Unsupported styles must be rejected (`TranslationError.styleUnsupported`), never silently treated as `.natural`.
- Engines never fabricate output, progress, download status, or translated text. `SystemTranslationEngine.translate(_:)` deliberately throws `.systemSessionRequired` because the real work belongs to the SwiftUI session.
- Errors are structured (`TranslationError`) and the keyboard maps them to explicit Arabic badges: `محدودة · كتاب العبارات`, `الوصول الكامل مطلوب`, `غير متاح`, etc.
- Engines must not perform work on the caller's main thread. Callers invoke them through async tasks/actors; the keyboard key-handling path never calls engines.

## 3. Registry, routing, and scoring

`EngineRegistry` is an immutable list of engines built per process:

- App: `EngineRegistry(engines: [GoogleTranslationEngine(), SystemTranslationEngine(), OfflinePhrasebookEngine()])`
- Keyboard: `EngineRegistry(engines: [GoogleTranslationEngine(), OfflinePhrasebookEngine()])`

`routes(for:style:preferredEngineID:)` returns one `EngineRoute` per engine (or only the preferred engine when a preferred ID is set) with live `capabilities`, live `availability`, `supportsPair`, `supportsStyle`, and a score. It never triggers downloads.

Scoring (`EngineRegistry.score`):

- Pair unsupported or availability `.unavailable` → `0`.
- Quality: `.general` +60, `.phrasebookOnly` +20, `.experimental` +10.
- Availability: `.ready` +40, `.needsDownload` +10.
- Style supported +5.
- Highest usable score wins; ties preserve registry order (Apple before phrasebook when both genuinely apply; in practice only one general engine exists).
- A `.needsDownload` route is still usable so the host app's system session can show iOS's download flow. If the pair is supported but style unsupported, `TranslationManager` throws `styleUnsupported` naming the best usable engine rather than switching styles silently.

## 4. Apple system translation adapter (host app only)

**Files:** `Shared/iOS/SystemTranslationEngine.swift`, `Shared/iOS/SystemTranslationCoordinator.swift`, `Shared/iOS/NaturalLanguageDetector.swift`.

- Framework: Apple `Translation` (iOS 18+), `LanguageAvailability`, `TranslationSession`, SwiftUI `.translationTask`.
- `availability(for pair:)` on physical devices calls `LanguageAvailability().status(from: Locale.Language(identifier:), to: Locale.Language(identifier:))` and maps `.installed → .ready`, `.supported → .needsDownload(...)`, `.unsupported → .unavailable(...)`, `@unknown default → .unavailable(...)`.
- Simulator (`#if targetEnvironment(simulator)`): explicitly `.unavailable` — Apple's Translation framework does not run there.
- `ar-IQ` has `appleLanguageIdentifier = nil`, so it is never routed to Apple.
- Capabilities claim the catalog languages that carry an Apple identifier, `.natural` only, `quality = .general`, `requiresDownload = true`, `isKeyboardUsable = false`.
- Translation path: `HomeViewModel` calls `registry.selectRoute`; if the selected route kind is `.system`, it builds notices (`.systemNeedsDownload` when needed, `.detectedApproximately`) and awaits `SystemTranslationCoordinator.translate(...)`. `HomeView` attaches `.translationTask(coordinator.configuration) { session in await coordinator.handle(session: session) }`. The coordinator triggers a `TranslationSession.Configuration(source:target:)`; same-pair repeats call `invalidate()` to obtain a fresh session. **No `TranslationSession` is stored** — it is used only inside the action closure, avoiding use-after-invalidation.
- Cancellation: coordinator generation/pending continuation; cancelPending on Home cancel, reset() on view disappearance.
- Language detection in the app uses `NaturalLanguageDetector` (`NLLanguageRecognizer`). Arabic script maps to `ar`; `ar-IQ` is never auto-detected; `zh`/`zh-Hans` → `zh-Hans`; `zh-Hant*` is rejected; only catalog languages with Apple identifiers are returned. Low confidence (< 0.65) sets `isApproximate`, which surfaces as a `.detectedApproximately` notice.

**Limitations:** not in Simulator, not in keyboard, no tone options, pair availability/device downloads controlled by Apple, actual supported pair list is whatever Apple ships on the user's iOS version/device. The iOS build and hosted tests pass in CI on the Simulator; the physical-device translation path remains unverified.

## 4b. Google translation engine

**File:** `Shared/Core/Translation/GoogleTranslationEngine.swift`.

- Endpoint: `https://translate.googleapis.com/translate_a/single?client=gtx&sl=…&tl=…&dt=t&q=…` — the keyless public endpoint used by the Google Translate web widget, **not** the official paid Cloud Translation API. It may change, rate-limit, or be blocked; failures are explicit.
- Language codes: catalog `bcp47` values, with `zh-Hans → zh-CN`, `zh-Hant → zh-TW`, and `ar-IQ` excluded (Google does not offer a distinct Iraqi dialect; the phrasebook handles it).
- Capabilities: general quality, `.natural` only, no download, keyboard-usable. Availability is reported ready; network failures surface when a request runs.
- Response parsing: joins the translated segments from Google's nested array reply. Empty or unparseable replies throw `.engineFailed` instead of returning invented text.
- Transport is injectable, so the Linux tests cover URL construction, parsing, HTTP errors, style rejection, and language claims without network access.
- Privacy: the text is sent to Google. In the keyboard this requires Full Access; see [PRIVACY.md](PRIVACY.md).

## 5. Offline phrasebook engine

**Files:** `Shared/Core/Translation/PhrasebookEngine.swift`, `Shared/Core/Resources/phrasebook.json`.

- Dataset: version `1.0.0`, license `CC0-1.0`, project-authored, 84 entries, 9,462 bytes, every entry containing `en`, `ar` (Modern Standard Arabic), and `ar-IQ` (experimental Iraqi Arabic). `reviewStatus` explicitly states it is **not native-speaker validated**; Iraqi Arabic is experimental.
- Bundling: `phrasebook.json` is copied into **both** the app and keyboard resources. `PhrasebookDataset.bundled()` uses `Bundle.module` under SwiftPM (`#if SWIFT_PACKAGE`) and `Bundle(for: PhrasebookBundleToken.self)` inside Xcode targets.
- Loading: lazy, guarded by `NSLock`; the first engine call loads/validates JSON and builds `index[languageID][normalizedText] -> PhrasebookEntry`. Validation rejects empty entries/text. Loading is never triggered by key taps.
- Lookup: trims text, normalizes via `TextUtilities.normalizedForLookup` (case folding, whitespace/diacritic/tatweel normalization), requires exact key match in the source column **and** a non-empty target-column text in the same entry. Both directions between columns are possible when the exact phrase exists (e.g. en→ar, ar→en, en→ar-IQ, ar-IQ→en). No word-by-word alignment, no fuzzy machine translation, no cross-language fallback.
- Styles: only `.natural`; anything else throws `.styleUnsupported`.
- Notices: always adds `.phrasebookLimited`; adds `.iraqiExperimental` when source or target is `ar-IQ`. `TranslationManager` upgrades a phrasebook result touching `ar-IQ` to `quality = .experimental`; everything else remains `.phrasebookOnly`. `TranslationResult.isLimited` is true for both non-general qualities.
- Miss behavior: throws `TranslationError.phraseNotFound`. The app shows the error; the keyboard shows `محدودة · كتاب العبارات` with the Arabic message "هذه العبارة غير موجودة في كتاب العبارات دون اتصال…".
- Performance: index construction is lazy and off-main; per-lookup cost is measured in [PERFORMANCE.md](PERFORMANCE.md) (Linux microbenchmark, not iOS).

### Keyboard clipboard auto-detection flow

`KeyboardTranslationController.translateClipboard(text:targetLanguageID:)`:

1. Reject empty or >600-character clipboard text with explicit states.
2. Detect language via `TranslationManager.detectLanguage` (NaturalLanguage on device; heuristic for Arabic script).
3. Arabic script: if target is `ar`, show "already the target language" error; otherwise try source `ar` first and, only on `.phraseNotFound`, try `ar-IQ` if target differs (experimental Iraqi path). Never claims success if neither phrase exists.
4. Non-Arabic: if detected language equals target → explicit "already the target language" error; if not in `{en, ar, ar-IQ}` → explicit limited message naming the detected language; if detection fails → explicit "couldn't identify as English or Arabic".
5. Requests use `preferredEngineID = OfflinePhrasebookEngine.engineID`.
6. Insert/Copy only on explicit user tap; results are never auto-inserted.

### Keyboard typed flow

`translateTyped(text:sourceLanguageID:targetLanguageID:)` uses the toolbar-selected source/target and the phrasebook engine only, with `.natural` style. `replaceableSource` is recorded only when `KeyboardTextExtractor.canReplaceSource(text)` (≤120 characters). The panel's Replace action re-extracts the context at tap time and aborts if it changed.

## 6. Language catalog (labels, not promises)

`TranslationLanguage.catalog` (14 IDs):

| ID | Name | Direction | Apple identifier | Phrasebook column | Notes |
| --- | --- | --- | --- | --- | --- |
| `en` | English | LTR | `en` | `en` | Keyboard layout |
| `ar` | Arabic (Modern Standard) | RTL | `ar` | `ar` | Keyboard layout; auto-detected for Arabic script |
| `ar-IQ` | Iraqi Arabic | RTL | — (never sent to Apple) | `ar-IQ` | **Experimental**, never auto-detected, no native-speaker validation |
| `fr`, `de`, `es`, `tr`, `ru`, `zh-Hans`, `ja`, `ko`, `it`, `pt`, `hi` | French, German, Spanish, Turkish, Russian, Chinese (Simplified), Japanese, Korean, Italian, Portuguese, Hindi | LTR | same as ID | — | Shown so users can select targets Apple may support; real support checked at runtime; **not in the phrasebook and have no keyboard layouts** |

Default settings: source `en`, target `ar`, style `.natural`, auto-detect off. If the user picks the same language for source and target, `AppModel.refreshRoutes()` normalizes the pair for display; translation requests still reject same-language with `TranslationError.sameLanguage`.

The app interface is Arabic (RTL): screens use `TranslationLanguage.arabicName` for language labels while `englishName` stays available for search and stable identifiers. Translated content keeps its own base direction (`DirectedText`, `semanticContentAttribute`).

## 7. Adding a new engine later (checklist)

Do not add unlicensed weights. Before registering any neural engine:

1. Verify **code license, model-weight license, tokenizer/vocabulary license, and training-data license separately** and record them in [LICENSING.md](LICENSING.md).
2. Keep the extension fast and small: the keyboard extension has strict memory/time limits. A heavy model must either stay app-only or use a separately reviewed lightweight runtime that is safe inside extensions; never add it to `KEYBOARD_SHARED_IOS`/keyboard registry without profiling on device and checking App Store extension rules.
3. Implement `TranslationEngine` (async, cancellable, honest `capabilities(for:)`/`availability(for:)`, explicit errors, never fake progress).
4. Add a `ModelPack` with a real `downloadURL`, implement `ModelDownloading`, and keep `ModelManager`'s validation/size checks; only show download controls that are wired to the real downloader.
5. Register it in `AppModel` (and in the keyboard only if it meets the extension constraints), add tests, measure real latency in [PERFORMANCE.md](PERFORMANCE.md), and label limited/experimental quality accurately.
6. Never silently fall back to the phrasebook for a failed general engine; forced-engine failures must stay explicit.
