# Translation Engines

## 1. Honest scope in one table

| Engine ID | Implementation | Available in | Quality label | Style support | Offline? | Real translation today? |
| --- | --- | --- | --- | --- | --- | --- |
| `google.translate` | `GoogleTranslationEngine` | **App and keyboard extension** (keyboard needs Full Access for network) | `general` | `.natural` only | No | Yes, for the catalog languages Google supports, through the public keyless `translate_a/single` endpoint. Text is sent to Google. Not the official paid API; it may change or be blocked. |
| `lingva.translate` | `LingvaTranslationEngine` | **App and keyboard extension** (keyboard needs Full Access) | `general` | `.natural` only | No | Yes, through a free public Lingva instance (`https://lingva.ml` by default), an open-source Google Translate front-end. Used as a fallback after the first engine fails. Public instances may be rate-limited or offline. |
| `apple.translation` | `SystemTranslationEngine` + `SystemTranslationCoordinator` | LingoKey **app only**, physical iOS 18+ device | `general` | `.natural` only | No (system-managed) | Yes, for language pairs Apple supports/installs on that device. Availability is queried live per directed pair. Translation is executed only inside SwiftUI's `.translationTask` session. |
| `offline.phrasebook` | `OfflinePhrasebookEngine` | **App and keyboard extension** | `phrasebookOnly`  | `.natural` only | Yes | Only for the **84 exact phrases** bundled in `Shared/Core/Resources/phrasebook.json`, across `en` and `ar` columns. Not free-form. |
| `neuralModel` | — | — | — | — | — | **Not implemented or shipped.** `EngineKind.neuralModel` and `ModelManager` exist only to support adding a future reviewed, licence-cleared pack; no weights, runtime, download URL, or downloader are present. |

The keyboard extension registry contains `GoogleTranslationEngine`, `LingvaTranslationEngine`, and `OfflinePhrasebookEngine`. The Apple engine and coordinator are not compiled into the extension. Without Full Access the keyboard forces the phrasebook (no network); with Full Access the registry tries Google first, then Lingva when Google fails, and the phrasebook for exact offline phrases. The keyboard toolbar can also set the source to auto-detect (`auto`), in which case `TranslationManager` runs the language detector before routing.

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

- App: `EngineRegistry(engines: [GoogleTranslationEngine(), LingvaTranslationEngine(), SystemTranslationEngine(), OfflinePhrasebookEngine()])`
- Keyboard: `EngineRegistry(engines: [GoogleTranslationEngine(), LingvaTranslationEngine(), OfflinePhrasebookEngine()])`

`routes(for:style:preferredEngineID:)` returns one `EngineRoute` per engine (or only the preferred engine when a preferred ID is set) with live `capabilities`, live `availability`, `supportsPair`, `supportsStyle`, and a score. It never triggers downloads.

Scoring (`EngineRegistry.score`):

- Pair unsupported or availability `.unavailable` → `0`.
- Quality: `.general` +60, `.phrasebookOnly` +20, `.experimental` +10.
- Availability: `.ready` +40, `.needsDownload` +10.
- Style supported +5.
- Highest usable score wins; ties preserve registry order (Google, then Lingva, then Apple in the app, then phrasebook when scores tie).
- A `.needsDownload` route is still usable so the host app's system session can show iOS's download flow. If the pair is supported but style unsupported, `TranslationManager` throws `styleUnsupported` naming the best usable engine rather than switching styles silently.
- When no engine is forced, `TranslationManager` tries the next-best route after a non-fatal engine failure (for example Google HTTP 429), names the engine that actually answered, and attaches the `.fallbackEngine` notice. Forced engines never fall back.

## 4. Apple system translation adapter (host app only)

**Files:** `Shared/iOS/SystemTranslationEngine.swift`, `Shared/iOS/SystemTranslationCoordinator.swift`, `Shared/iOS/NaturalLanguageDetector.swift`.

- Framework: Apple `Translation` (iOS 18+), `LanguageAvailability`, `TranslationSession`, SwiftUI `.translationTask`.
- `availability(for pair:)` on physical devices calls `LanguageAvailability().status(from: Locale.Language(identifier:), to: Locale.Language(identifier:))` and maps `.installed → .ready`, `.supported → .needsDownload(...)`, `.unsupported → .unavailable(...)`, `@unknown default → .unavailable(...)`.
- Simulator (`#if targetEnvironment(simulator)`): explicitly `.unavailable` — Apple's Translation framework does not run there.
- Capabilities claim the catalog languages that carry an Apple identifier, `.natural` only, `quality = .general`, `requiresDownload = true`, `isKeyboardUsable = false`.
- Translation path: `HomeViewModel` calls `registry.selectRoute`; if the selected route kind is `.system`, it builds notices (`.systemNeedsDownload` when needed, `.detectedApproximately`) and awaits `SystemTranslationCoordinator.translate(...)`. `HomeView` attaches `.translationTask(coordinator.configuration) { session in await coordinator.handle(session: session) }`. The coordinator triggers a `TranslationSession.Configuration(source:target:)`; same-pair repeats call `invalidate()` to obtain a fresh session. **No `TranslationSession` is stored** — it is used only inside the action closure, avoiding use-after-invalidation.
- Cancellation: coordinator generation/pending continuation; cancelPending on Home cancel, reset() on view disappearance.
- Language detection in the app uses `NaturalLanguageDetector` (`NLLanguageRecognizer`). Arabic script maps to `ar`; `zh`/`zh-Hans` → `zh-Hans`; `zh-Hant*` is rejected; only catalog languages with Apple identifiers are returned. Low confidence (< 0.65) sets `isApproximate`, which surfaces as a `.detectedApproximately` notice.

**Limitations:** not in Simulator, not in keyboard, no tone options, pair availability/device downloads controlled by Apple, actual supported pair list is whatever Apple ships on the user's iOS version/device. The iOS build and hosted tests pass in CI on the Simulator; the physical-device translation path remains unverified.

## 4b. Google translation engine

**File:** `Shared/Core/Translation/GoogleTranslationEngine.swift`.

- Endpoint: `https://translate.googleapis.com/translate_a/single?client=gtx&sl=…&tl=…&dt=t&q=…` — the keyless public endpoint used by the Google Translate web widget, **not** the official paid Cloud Translation API. It may change, rate-limit, or be blocked; failures are explicit.
- Language codes: catalog `bcp47` values, with `zh-Hans → zh-CN`, `zh-Hant → zh-TW`, .
- Capabilities: general quality, `.natural` only, no download, keyboard-usable. Availability is reported ready; network failures surface when a request runs.
- Response parsing: joins the translated segments from Google's nested array reply. Empty or unparseable replies throw `.engineFailed` instead of returning invented text.
- Transport is injectable, so the Linux tests cover URL construction, parsing, HTTP errors, style rejection, and language claims without network access.
- Privacy: the text is sent to Google. In the keyboard this requires Full Access; see [PRIVACY.md](PRIVACY.md).

## 4c. Lingva translation engine

**File:** `Shared/Core/Translation/LingvaTranslationEngine.swift`.

- Endpoint: `https://lingva.ml/api/v1/<source>/<target>/<url-encoded text>` (configurable `instance`), the public REST API of [Lingva Translate](https://github.com/TheDavidDelta/lingva-translate), an open-source Google Translate front-end.
- Parses `{"translation": "..."}`. HTTP or JSON failures become explicit `.engineFailed` errors; nothing is invented.
- Same catalog language codes as Google (`GoogleTranslationEngine.googleCode`).
- Registered as the second route, so the manager uses it only when the first engine fails and the user has not forced an engine.
- Transport is injectable for Linux tests. Text leaves the device; see [PRIVACY.md](PRIVACY.md).

## 5. Offline phrasebook engine

**Files:** `Shared/Core/Translation/PhrasebookEngine.swift`, `Shared/Core/Resources/phrasebook.json`.

- Dataset: version `1.0.0`, license `CC0-1.0`, project-authored, 84 entries, 7,452 bytes, every entry containing `en` and `ar` (Modern Standard Arabic). `reviewStatus` explicitly states it is **not native-speaker validated**.
- Bundling: `phrasebook.json` is copied into **both** the app and keyboard resources. `PhrasebookDataset.bundled()` uses `Bundle.module` under SwiftPM (`#if SWIFT_PACKAGE`) and `Bundle(for: PhrasebookBundleToken.self)` inside Xcode targets.
- Loading: lazy, guarded by `NSLock`; the first engine call loads/validates JSON and builds `index[languageID][normalizedText] -> PhrasebookEntry`. Validation rejects empty entries/text. Loading is never triggered by key taps.
- Lookup: trims text, normalizes via `TextUtilities.normalizedForLookup` (case folding, whitespace/diacritic/tatweel normalization), requires exact key match in the source column **and** a non-empty target-column text in the same entry. Both directions between columns are possible when the exact phrase exists (e.g. en→ar, ar→en). No word-by-word alignment, no fuzzy machine translation, no cross-language fallback.
- Styles: only `.natural`; anything else throws `.styleUnsupported`.
- Notices: always adds `.phrasebookLimited`. Results remain `.phrasebookOnly`. `TranslationResult.isLimited` is true for both non-general qualities.
- Miss behavior: throws `TranslationError.phraseNotFound`. The app shows the error; the keyboard shows `محدودة · كتاب العبارات` with the Arabic message "هذه العبارة غير موجودة في كتاب العبارات دون اتصال…".
- Performance: index construction is lazy and off-main; per-lookup cost is measured in [PERFORMANCE.md](PERFORMANCE.md) (Linux microbenchmark, not iOS).

### Keyboard clipboard auto-detection flow

`KeyboardTranslationController.translateClipboard(text:targetLanguageID:preferredEngineID:)`:

1. Reject empty or >600-character clipboard text with explicit states (the activation-time policy may already ignore over-limit text before this call).
2. Detect language off-main via `TranslationManager.detectLanguage` (NaturalLanguage on device, heuristic fallback); Arabic script is treated as Modern Standard Arabic (`ar`).
3. Target direction is decided by `KeyboardViewController` before calling: usually the selected target; but copied text already in the current target language is translated back into a concrete selected source (bidirectional). With source set to `auto`, copied text is translated into the selected target. Unsupported/same-language pairs are ignored by `ClipboardSuggestionPolicy`.
4. With Full Access (`preferredEngineID == nil`) the request uses the general routes (Google, then Lingva fallback, then phrasebook) and can handle any detected catalog language. Without Full Access `preferredEngineID` is `OfflinePhrasebookEngine.engineID`, so only exact English/Arabic phrases work and forced engines never fall back.
5. Results/errors are shown only in the display-only translation bubble (spinner while loading, close button/tap to dismiss, full text without ellipsis; the bubble scrolls internally if the translation is taller than the available keyboard space). Automatic handling records the pasteboard `changeCount` locally so each copied change is translated automatically once; reopening the keyboard with the same clipboard does not auto-translate again, and tapping the translation key shows the cached bubble or translates the current clipboard on demand. Nothing is inserted or copied automatically.

### Keyboard typed flow

`translateTyped(text:sourceLanguageID:targetLanguageID:preferredEngineID:)` uses the toolbar-selected source and target with `.natural` style. `sourceLanguageID == nil` means auto-detect (resolved inside `TranslationManager`); the request carries the exact extracted source text. With Full Access `preferredEngineID == nil` (Google → Lingva fallback → phrasebook); without Full Access it is forced to the phrasebook. On success `KeyboardViewController` sets `pendingAutoReplace`, re-extracts the prefix before the cursor, replaces it with the translation automatically only if it still matches (≤120-character verified source), and hides the panel with no extra result interface; failures show the explicit error panel. Typed text longer than the 500-character context limit is never extracted.

## 6. Language catalog (labels, not promises)

`TranslationLanguage.catalog` (13 IDs):

| ID | Name | Direction | Apple identifier | Phrasebook column | Notes |
| --- | --- | --- | --- | --- | --- |
| `en` | English | LTR | `en` | `en` | Keyboard layout |
| `ar` | Arabic (Modern Standard) | RTL | `ar` | `ar` | Keyboard layout; auto-detected for Arabic script |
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
6. Make any fallback explicit: `TranslationManager` tries the next-ranked route only when no engine was forced and appends `.fallbackEngine`, naming the engine that actually answered. Forced-engine failures stay explicit.
