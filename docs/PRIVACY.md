# Privacy & Data

## Short version

- LingoKey has **no accounts, ads, analytics, tracking, telemetry, or LingoKey servers**.
- Three translation paths exist: **Google Translate** (public keyless Google web endpoint) with **Lingva Translate** (public keyless Lingva instance) as a fallback, **Apple system Translation** (host app on physical iOS 18+ devices), and the bundled **offline phrasebook**.
- **Google and Lingva translation send the text you ask to translate to those services over the network.** In the keyboard this requires Full Access. LingoKey adds no tracking of its own.
- The keyboard reads the clipboard automatically **only with Full Access**: once per new pasteboard change at activation or when iOS reports a change, and on demand when you tap the translation key. It shows a display-only full-text translation bubble and never inserts or copies anything by itself.
- It does **not** log keystrokes or record typed text, clipboard contents, or translations.
- History is **off by default**; favorites are explicit; local data is clearable.
- Apple's system Translation framework is an OS service; LingoKey sends it only the text you asked to translate.

## 1. Data flows and storage

| Data | Where it lives | When | Retention / control |
| --- | --- | --- | --- |
| Settings (`sourceLanguageID`, `targetLanguageID`, `style`, `autoDetectSource`, `historyEnabled`, `clipboardSuggestionsEnabled`, `hapticsEnabled`, `hasCompletedOnboarding`, optional `preferredEngineID`) | App Group `UserDefaults` suite `group.com.lingokey.app` under keys `lingokey.settings.*` (fallback `.standard` if the suite is unavailable) | When you change a setting / finish onboarding | Overwritten on change; cleared with app data deletion. No text or translation content is stored here. |
| History (up to 200 entries: source/translated text, language IDs, style, engine name, quality, timestamp) | `LingoKeyData/translation-library.json` in the App Group container | **Only when History is enabled.** The app saves after an explicit translation. The keyboard saves only after an action that changes text (automatic replace, Insert, or Copy), only if History is enabled at that moment, and only with Full Access + shared container. | Off by default; per-item delete; Clear history; Delete all data. Writes are atomic and use `.completeFileProtection` on iOS. |
| Favorites | Same `translation-library.json` | Only when you explicitly tap Favorite/heart | Per-item delete; Clear favorites; Delete all data. |
| In-memory translation cache | Process memory only (≤16 results) | During app/keyboard session | Cleared on memory warning, "clear cache", delete-all-data, or process exit. |
| Clipboard translation state | Keyboard process memory: clipboard text while detecting/translating and the local fingerprint (`lastHandledFingerprint`). Extension-local `UserDefaults` stores one integer, the handled pasteboard `changeCount` (`lingokey.keyboard.autoHandledClipboardChangeCount`). | While the keyboard is active with Full Access; the integer counter persists across keyboard reopens/extension relaunches | Clipboard text and fingerprint are never persisted. The stored counter contains no clipboard text and only prevents repeating automatic translation for the same pasteboard change; tapping the translation key still translates on demand. |
| Clipboard content | Keyboard memory, then the display-only bubble | Automatic read at activation or a new pasteboard change with Full Access (once per change); otherwise read only when you tap the translation key | Not logged. The bubble shows the translation, not the original clipboard text. Nothing is inserted or copied automatically. |
| Text sent for translation | Google, Lingva (network) and/or Apple's Translation framework | Only when you tap Translate/Insert/translation key, or when the automatic clipboard translation runs once per copied change with Full Access | Those services handle the text under their own terms and retention policies. LingoKey keeps no server and no copy. |
| Typed source/translated text in keyboard panel | Keyboard memory while the panel is visible | Only after you tap Translate | Never logged; discarded when you type, dismiss, or the keyboard goes away. |
| Model pack state (`model-packs.json`, `ModelPacks/`) | `LingoKeyData` in the App Group container | Only if a future downloadable pack is installed with a real downloader | Currently unused in practice (no pack has a download URL/downloader); the phrasebook is bundled read-only. |
| Bundled phrasebook | App/keyboard bundle resources | Always | Read-only; not personal data. |

No iCloud sync, no Keychain usage, no contacts/photos/location/microphone/camera access, no third-party SDKs.

## 2. Keystroke, text, and clipboard handling

- **Key taps never log or persist text.** Inserting/deleting/shift/space/return are handled synchronously on the main thread. No network, JSON decoding, or file I/O happens on that path.
- **Typed translation** reads at most 500 characters before the cursor only when you tap the toolbar **Translate** button. On success the source text is replaced by the translation; no extra result interface is shown.
- **Automatic clipboard translation:** with Full Access, the keyboard reads `UIPasteboard.general.string` automatically when it becomes active or when the visible pasteboard counter changes, but only once per `changeCount`. Eligible new text (trimmed, non-empty, within length limits, not the target language) is translated automatically once and displayed in a display-only bubble with full wrapped text, a close button, and internal scrolling for unusually long translations. Reopening the keyboard does not auto-translate the same copied change again; tapping the translation key shows the cached bubble or translates the current clipboard on demand. Nothing is inserted or copied automatically. There is no background polling or continuous monitoring. Without Full Access the clipboard is not read.
- **Pasteboard change counter:** while the keyboard is visible with Full Access, it checks `UIPasteboard.general.changeCount` every 0.8 s and reads the clipboard text once when the counter changes. The last automatically handled counter is persisted as an integer in extension-local `UserDefaults` so reopening the keyboard skips automatic re-translation; changing the pasteboard increments the counter and is handled once automatically. There is no background polling when the keyboard is not visible, and no content is read when the counter is unchanged.
- **No logging of raw text:** app/extension/core code contains no `print`, `NSLog`, or `os_log` calls for user content.
- **Clipboard filtering:** `ClipboardSuggestionPolicy` ignores empty/too-short/too-long text, control characters/no-letter text, URL/email-looking text, already-shown fingerprints, text already in the target language, and unsupported pairs. The fingerprint is a salted FNV-1a 64-bit value used only for in-memory equality checks; it is not a cryptographic hash and is never logged or persisted. (Automatic repeat prevention across reopens uses the separate persisted pasteboard `changeCount` integer, not the fingerprint.)

## 3. Full Access — accurate explanation

`LingoKeyKeyboard/Info.plist` sets `RequestsOpenAccess = YES`. iOS labels this "Allow Full Access" and warns that it allows the keyboard to access the network and transmit data. Here is what LingoKey does:

| Capability | Without Full Access | With Full Access |
| --- | --- | --- |
| Typing (English/Arabic, shift, delete, pages, globe, haptics) | Works | Works |
| Reading shared settings from the containing app's shared container | Read-only access works | Works |
| Reading the bundled phrasebook (in the extension's own bundle) | Works | Works |
| Offline phrasebook translation | Works | Works |
| Google (and Lingva fallback) translation in the keyboard | **Not available** (no network access; phrasebook only) | Available (network access); Lingva is tried when Google fails |
| Reading the clipboard | **Blocked in code** (`hasFullAccess` check; the clipboard is not read and no bubble is shown) | Read automatically once per new pasteboard change at activation / when the counter changes, and on demand from the translation key, to show the translation bubble |
| Writing keyboard history to the shared App Group library | **Not attempted** | Only after automatic replace/Insert/Copy, only if History is enabled at that moment |
| Network / data transmission | No network access | User-initiated Google translation requests, with Lingva fallback only if Google fails; no LingoKey server |

LingoKey requests Full Access so clipboard translation, Google/Lingva translation, and optional keyboard history sharing can work. Grant it only if you want those features.

## 4. Apple system Translation framework

- Only the host app uses `Translation` / `LanguageAvailability`; it is not compiled into the keyboard.
- Apple's framework may check availability and manage language downloads through iOS; that processing is governed by Apple's frameworks and privacy terms.
- Text is passed to the translation session only when you tap **Translate** on a route that selects Apple Translation.
- On-device language detection uses Apple's `NaturalLanguage` framework in the app and in the keyboard's clipboard path (`NaturalLanguageDetector`), off-main through the manager.

## 5. User controls & deletion

- **Settings → History**: off by default; turning it off stops new saves (existing entries remain until cleared).
- **Library**: delete individual history entries/favorites, Clear history, Clear favorites, all with confirmations.
- **Privacy & Data → Delete history, favorites & cache**: clears `translation-library.json` contents and the in-memory translation cache; it does not reset settings or the bundled phrasebook.
- **App deletion** removes the app/extension sandbox and, on iOS, the app's App Group container according to system behavior.
- There is no sync, so deletion on one device does not affect any other device.

## 6. App Store privacy answers

| Question | Answer supported by the code |
| --- | --- |
| Data used to track you | **No** (`NSPrivacyTracking = false`, empty tracking domains) |
| Third-party SDKs | None (Google is called through a plain HTTPS endpoint, not a bundled SDK) |
| Privacy manifest (`PrivacyInfo.xcprivacy`) | Included in both app and keyboard resources; declares `NSPrivacyCollectedDataTypes = []`, UserDefaults reason `1C8F.1`/`CA92.1`, file-timestamp reason `C617.1` |

Because text is sent to Google (and Lingva when used as fallback) when a web engine is used, the App Store privacy answers must be reviewed before submission and should disclose the user content sent off device if Apple's current definitions require it. This document is an engineering record, not legal advice.
