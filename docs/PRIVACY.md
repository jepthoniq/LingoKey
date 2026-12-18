# Privacy & Data

## Short version

- LingoKey has **no accounts, ads, analytics, tracking, telemetry, or LingoKey servers**, and its app/keyboard/core code makes **no network requests** (there is no `URLSession`, socket, or third-party SDK usage in the app, extension, or shared core).
- It does **not** log keystrokes or collect/record typed text, clipboard contents, or translations.
- Translation happens only when you explicitly ask for it.
- History is **off by default**; favorites are explicit; local data is clearable.
- Apple's system Translation framework (host app, physical iOS 18+ devices) is an OS service; LingoKey sends it only the text you asked to translate. iOS may manage language downloads under Apple's terms.

## 1. Data flows and storage

| Data | Where it lives | When | Retention / control |
| --- | --- | --- | --- |
| Settings (`sourceLanguageID`, `targetLanguageID`, `style`, `autoDetectSource`, `historyEnabled`, `clipboardSuggestionsEnabled`, `hapticsEnabled`, `hasCompletedOnboarding`, optional `preferredEngineID`) | App Group `UserDefaults` suite `group.com.lingokey.app` under keys `lingokey.settings.*` (fallback `.standard` if suite unavailable) | When you change a setting / finish onboarding | Overwritten on change; cleared with app data deletion. No text or translation content is stored here. |
| History (up to 200 entries: source/translated text, language IDs, style, engine name, quality, timestamp) | `LingoKeyData/translation-library.json` in the App Group container | **Only when History is enabled in the app.** App saves after an explicit translation. Keyboard saves only on explicit **Insert/Copy**, only if History is enabled at that moment, only with Full Access + shared container. | Off by default; per-item delete; Clear history; Delete all data. Writes are atomic and use `.completeFileProtection` on iOS. |
| Favorites | Same `translation-library.json` | Only when you explicitly tap Favorite/heart | Per-item delete; Clear favorites; Delete all data. |
| In-memory translation cache | Process memory only (≤16 results) | During app session | Cleared on memory warning, "clear cache", delete-all-data, or process exit. |
| Keyboard clipboard suggestion state | Keyboard process memory only: pending clipboard text, local fingerprint, `lastHandledFingerprint` | While keyboard is active | Never persisted; cleared on dismiss/typing/teardown. Fingerprint is a local deterministic digest used only for in-memory deduplication. |
| Clipboard content (explicit toolbar translate) | Keyboard memory while the result panel shows (pending suggestion text is also in memory while a banner is visible) | Only after you tap the clipboard toolbar button with Full Access (or tap the opt-in suggestion banner) | Not logged. If you then tap **Insert** or **Copy**, history is saved under the normal rules (History enabled + Full Access); otherwise discarded on dismiss/typing. |
| Typed source/translated text in keyboard panel | Keyboard memory while panel is visible | Only after you tap Translate | Never logged; discarded when you type, dismiss, or the keyboard goes away. Replace never writes history. |
| Model pack state (`model-packs.json`, `ModelPacks/`) | `LingoKeyData` in App Group container | Only if a future downloadable pack is installed with a real downloader | Currently unused in practice (no pack has a download URL/downloader); phrasebook is bundled read-only. |
| Bundled phrasebook | App/keyboard bundle resources | Always | Read-only; not personal data. |

No iCloud sync, no Keychain usage, no contacts/photos/location/microphone/camera access, no third-party SDKs.

## 2. Keystroke, text, and clipboard handling

- **Key taps never log or persist text.** Inserting/deleting/shift/space/return are handled synchronously on the main thread. No network, JSON decoding, or file I/O happens on that path.
- **Typed translation** reads at most 500 characters before the cursor only when you tap the toolbar **Translate** button; the text stays in memory for the request and panel. Typing again cancels the request and dismisses the panel.
- **Clipboard suggestions (opt-in, default OFF):** only if you enable *Clipboard suggestions* in the app **and** Full Access is on, the keyboard reads `UIPasteboard.general.string` once when it becomes active. A compact "Translate copied text?" banner appears for eligible new text (trimmed, non-empty, within auto-clipboard suggestion length limits, not already handled). **Nothing is translated or inserted until you tap the banner.** Typing or dismissing clears it. The same clipboard content is not suggested again after being shown. There is no background polling or continuous monitoring.
- **Clipboard toolbar button (explicit action):** requires Full Access. If Full Access is off, the keyboard shows an explicit "Full Access needed" state and does not read the pasteboard. With access, it reads the clipboard once, translates through the phrasebook only on your tap, and never inserts automatically.
- **No logging of raw text:** app/extension/core code contains no `print`, `NSLog`, or `os_log` calls for user content. Library write errors are swallowed without logging content or paths.
- **Clipboard suggestion filtering:** `ClipboardSuggestionPolicy` ignores empty/too-short/too-long text, control characters/no-letter text, URL/email-looking text (`http://`, `https://`, `www.`, `://`, or a no-space `@`+`.` string), the same fingerprint already shown (in-memory dedupe), text already in the target language, and unsupported pairs. The fingerprint is a salted FNV-1a 64-bit value used only for equality checks in memory; it is **not** a cryptographic hash and is never logged or persisted. Raw clipboard text is not persisted beyond the in-memory banner/result lifetime.

## 3. Full Access — accurate explanation

`LingoKeyKeyboard/Info.plist` sets `RequestsOpenAccess = YES` because optional features need it. iOS labels this "Allow Full Access" and warns that it allows the keyboard to access the network and transmit data. Here is what LingoKey actually does:

| Capability | Without Full Access | With Full Access |
| --- | --- | --- |
| Typing (English/Arabic, shift, delete, pages, globe, haptics) | Works | Works |
| Reading shared settings from the containing app's shared container | Read-only access works | Works |
| Reading the bundled phrasebook (in the extension's own bundle) | Works | Works |
| Typed translation with the bundled phrasebook | Works | Works |
| Reading the clipboard (suggestion banner or toolbar button) | **Blocked in code** (`hasFullAccess` check; explicit message) | Allowed only per Section 2 (opt-in suggestion at activation or explicit tap) |
| Writing keyboard history to the shared App Group library | **Not attempted** (needs Full Access + History on + shared container) | Only on explicit Insert/Copy, only if History is enabled at that moment (latest shared setting is read at tap time) |
| Network / data transmission | No network code exists | **Still no network code exists** in the keyboard or shared core |

LingoKey requests Full Access solely so clipboard features and optional keyboard history sharing can work. Grant it only if you want those features.

## 4. Apple system Translation framework

- Only the host app uses `Translation` / `LanguageAvailability`; it is not compiled into the keyboard.
- LingoKey itself makes no network calls. Apple's framework may check availability and manage language downloads through iOS; that processing is governed by Apple's frameworks and privacy terms, not by a LingoKey server.
- Text is passed to the translation session only when you tap **Translate** on a route that selects Apple Translation. It is not sent to the phrasebook engine or any third party by LingoKey.
- On-device language detection uses Apple's `NaturalLanguage` framework in the app and, in the keyboard, only when you tap clipboard translation (off-main via the manager). The phrasebook itself does not need NaturalLanguage.

## 5. User controls & deletion

- **Settings → History**: off by default; turning it off stops new saves (existing entries remain until cleared).
- **Library**: delete individual history entries/favorites, Clear history, Clear favorites, all with confirmations.
- **Privacy & Data → Delete history, favorites & cache**: clears `translation-library.json` contents and the in-memory translation cache; it does not reset settings or the bundled phrasebook.
- **App deletion** removes the app/extension sandbox and, on iOS, the app's App Group container according to system behavior.
- There is no sync, so deletion on one device does not affect any other device.

## 6. Suggested App Store privacy answers

| Question | Answer supported by the code |
| --- | --- |
| Data used to track you | **No** (`NSPrivacyTracking = false`, empty tracking domains) |
| Data linked to you / collected | **None** — the app collects no data; history/favorites/settings remain on-device and are not transmitted |
| Third-party SDKs | None |
| Privacy manifest (`PrivacyInfo.xcprivacy`) | Included in both app and keyboard resources; declares `NSPrivacyCollectedDataTypes = []`, UserDefaults reason `1C8F.1`/`CA92.1`, file-timestamp reason `C617.1` |

If you later add any network engine, analytics, crash reporting, or cloud sync, this document, the privacy manifests, and the App Store answers must be updated before release.
