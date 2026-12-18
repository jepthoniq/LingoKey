# LingoKey

A free, offline-first, **user-initiated** translation app + custom iOS keyboard extension written in SwiftUI and UIKit.
It types in English and Arabic, translates only when you ask, ships no accounts/ads/analytics/paid APIs, and is honest about what each translation path can and cannot do.
The app interface is in Arabic (RTL).

> **Build status**
>
> Repository: **https://github.com/jepthoniq/LingoKey** (public, branch `main`).
> CI runs on GitHub Actions (`.github/workflows/ios.yml`, runner label `xcode-27`, Xcode 27.1). The following **were actually run**:
>
> | Check | Result |
> | --- | --- |
> | GitHub Actions run [50313500494](https://github.com/jepthoniq/LingoKey/actions/runs/50313500494) (commit `0e6e154`) | **All 3 jobs green**: core tests, iOS Simulator build + hosted tests, unsigned IPA |
> | Hosted iOS tests (run [50309327166](https://github.com/jepthoniq/LingoKey/actions/runs/50309327166)) | **99 test cases passed** (82 core + 17 iOS), `** TEST SUCCEEDED **` |
> | Core unit tests (`swift test`, Linux Swift 6.4.2 via WSL) | **82 tests, 0 failures** |
> | Swift syntax parse of all 55 project Swift files (Linux `swiftc -frontend -parse`) | **52 parsed, 0 failures** |
> | Xcode project structural validator (`Scripts/validate_project.py`) | **740 checks passed** |
> | Unsigned IPA (CI artifact `LingoKey-unsigned-ipa`) | **Archive succeeded**; `Payload/LingoKey.app` + embedded `PlugIns/LingoKeyKeyboard.appex`; **must be re-signed before installing** |
>
> **Verified in CI:** Xcode builds/archives the app and keyboard extension, the iOS unit tests pass on the Simulator, and the unsigned IPA is produced.
>
> **Still unverified (no physical device or signing identity):** real device installation, signed provisioning, App Groups on device, Apple Translation on a device, keyboard activation/Full Access/clipboard/haptics behavior, UI/accessibility/iPad/landscape review, and on-device performance.
>
> The Arabic UI localization was validated on Linux (parse + core tests) and built/tested successfully in CI (run 50288025474).

---

## Does it translate all languages? No — here is the exact truth

| Context | Engine | What actually works | What does **not** work |
| --- | --- | --- | --- |
| **LingoKey app** | **Google Translate** (public keyless web endpoint, unofficial) | General-purpose multilingual translation between the catalog languages Google supports. Sends the text to Google and needs a network connection. Selected first for supported pairs. | Not an official Google API; it may change or be blocked. No Iraqi dialect support (`ar-IQ` stays on the phrasebook). Full tone control is not available (Natural only). |
| **LingoKey app** | Apple system Translation framework (iOS 18+, physical device only) | General-purpose translation for language pairs Apple supports **on that device**, checked live with `LanguageAvailability`. Runs only when you tap **Translate**. May ask iOS to download a language pair. | Does not run in the Simulator. Does not work for pairs Apple does not support (e.g. Iraqi Arabic `ar-IQ` is not sent to Apple). No tone control (Natural only). |
| **LingoKey app** | Bundled **Offline Phrasebook** | Exact lookup of **84 project-authored phrases** in English, Modern Standard Arabic, and experimental Iraqi Arabic (`en`, `ar`, `ar-IQ`), in either direction between those columns when the normalized text matches exactly. Works offline. | Not free-form translation. Not word-by-word. Returns an explicit "not in the offline phrasebook" error for anything else. Iraqi Arabic entries are experimental and **not validated by native speakers**. |
| **Keyboard extension** | **Google Translate** (with Full Access) + bundled **Offline Phrasebook** | With Full Access: Google translates free-form text for normal pairs, and the phrasebook handles `ar-IQ` and exact offline phrases. Without Full Access: phrasebook only (no network). | Requires Full Access for network access. No tone selection. Typing layouts exist only for English and Arabic. |

The language catalog (`Shared/Core/Models/TranslationLanguage.swift`) lists 14 language IDs (English, Arabic, Iraqi Arabic, French, German, Spanish, Turkish, Russian, Chinese Simplified, Japanese, Korean, Italian, Portuguese, Hindi). **Being in the catalog is not a support claim** for the phrasebook or Apple Translation; Google covers most of them, and the app queries engines at runtime and shows explicit unavailable/needs-download/unsupported states.

**Bottom line:** the app and keyboard can translate general text between many languages through Google (keyboard: Full Access required), the app also has Apple's on-device system translation, and a small exact-phrase offline phrasebook (including experimental Iraqi Arabic) works without any network. No fabricated results, fake downloads, or silent fallbacks.

---

## Features

**Host app (SwiftUI, iOS 18+):**
- Arabic (RTL) interface across 8 screens inside a root/tab container (`RootView`/`MainTabView`): Onboarding/Welcome, Home, Languages, Models & Packs, Library (History & Favorites), Settings, Privacy & Data, Help & Setup.
- Free: no StoreKit/IAP, no ads, no accounts, no telemetry, no paid APIs, no keys, no backend. (Google translation uses a keyless public endpoint and sends text to Google; see the privacy docs.)
- Home translates on explicit tap, shows which engine actually handled the request, quality label/notices, and engine duration.
- History is **off by default**; favorites are explicit; both are local and clearable; delete-all removes history, favorites, and the in-memory cache.
- Engine status queried live; phrasebook shows real dataset byte size; model pack manager supports install/progress/cancel/retry/storage/remove with an injected downloader, but **no download URL and no downloader are configured** in this build (no fake download controls).

**Keyboard extension (`UIInputViewController`):**
- Fast main-thread typing path: insert/delete/shift/space/return/`123`/`#+=`/ABC/globe; no inference, JSON decoding, file I/O, or network on key taps.
- English QWERTY and Arabic layouts (RTL-aware), number and symbol pages, shift/caps, repeating backspace.
- iOS-style long-press alternates on letter keys (accented Latin letters, Arabic hamza/letter variants) with slide-to-select.
- The Arabic letter page matches the stock iOS structure: 9 letters plus Backspace on the third row, a dedicated diacritics key in the bottom row, and no Shift key.
- Public `handleInputModeList(from:with:)` globe switching (uses `advanceToNextInputMode()` when no event is available); globe omitted when `needsInputModeSwitchKey == false`.
- Light/dark theme; adaptive height via an auto-layout constraint updated on width/state changes.
- Translation is async off the main thread through `TranslationManager` (actor) with cancellation, generation tokens, stale-result protection, and explicit errors.
- Clipboard is read **only** when the keyboard becomes active with Full Access (and when iOS reports a pasteboard change while it is visible). Eligible copied text is translated automatically and shown in a display-only bubble with a close button; nothing is inserted or copied without the user. Never monitors the clipboard in the background; never logs clipboard text.
- Typed translation uses selected source/target. When the user taps Translate, a successful result automatically replaces the source text before the cursor (up to the 500-character context limit) with no extra result interface. Typing dismisses/cancels the panel.
- History from the keyboard is written off the main thread only on Insert/Copy, only when history is enabled, and requires Full Access (App Group write).
- The keyboard's notices, result panel, toolbar and clipboard bubble are labeled in Arabic; the key layouts stay English/Arabic.

See [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) for the complete implemented vs incomplete vs unverified list.

---

## Credit

© 2026 **حسين علي الجبوري** (Hussein Ali Al-Jabouri). The credit is shown in the app's Settings/About and Help screens, and in this documentation.

---

## Repository layout

```
LingoKey/
├── Package.swift                     # SwiftPM package for the Linux/macOS-validated core + benchmark
├── LingoKey.xcodeproj/               # Generated Xcode project + shared scheme
├── LingoKey/                         # Host app target (SwiftUI)
│   ├── Assets.xcassets/              # AppIcon (generated original) + AccentColor
│   ├── Info.plist
│   ├── LingoKey.entitlements         # App Group group.com.lingokey.app
│   └── PrivacyInfo.xcprivacy
├── LingoKeyKeyboard/                 # Keyboard extension target (UIKit)
│   ├── Info.plist
│   ├── LingoKeyKeyboard.entitlements # App Group group.com.lingokey.app
│   └── PrivacyInfo.xcprivacy
├── Shared/
│   ├── Core/                         # Platform-independent, Foundation-only
│   │   ├── Models/                   # languages, requests/results/errors, history models
│   │   ├── Persistence/              # TranslationLibrary, ModelManager
│   │   ├── Translation/              # protocol, registry, detector, manager, phrasebook engine
│   │   ├── Utilities/                # keyboard layouts, text extraction, clipboard policy, shift state
│   │   └── Resources/phrasebook.json # Project-authored CC0-1.0 exact phrases
│   └── iOS/                          # App Group storage, shared prefs, NaturalLanguage, Apple Translation
├── LingoKeyTests/
│   ├── Core/                         # 82 SwiftPM/XCTest core tests
│   └── iOS/                          # App Group, prefs, NaturalLanguage, Apple engine tests (17 hosted tests)
├── Benchmarks/LingoKeyBench.swift    # Release microbenchmarks for the core
├── Scripts/
│   ├── generate_xcodeproj.py         # Regenerates LingoKey.xcodeproj deterministically
│   ├── validate_project.py           # Structural validator for pbxproj/scheme/plists/assets
│   └── generate_app_icon.py          # Original app icon generator (Pillow)
├── .github/workflows/ios.yml         # GitHub Actions: core, iOS Simulator tests, unsigned IPA
└── docs/                             # Setup, architecture, engines, licensing, privacy, testing, performance
```

---

## Quick start

**Option A — download from CI (no Mac needed for the build):**
1. Open the latest green run: https://github.com/jepthoniq/LingoKey/actions
2. Download the `LingoKey-unsigned-ipa` artifact (a zip containing `LingoKey-unsigned.ipa`).
3. Re-sign the IPA with your own Apple team/certificate and a provisioning profile that allows App Groups (`group.com.lingokey.app` for both bundle IDs), then install it (for example with Apple Configurator, Xcode Devices, or a signing tool). The unsigned IPA itself will not install.

**Option B — build on a Mac with Xcode:**
1. Clone https://github.com/jepthoniq/LingoKey.
2. Open `LingoKey.xcodeproj` in Xcode.
3. Select the **LingoKey** project → target **LingoKey** → *Signing & Capabilities* → choose your Team. Do the same for **LingoKeyKeyboard** (same Team; the App Group `group.com.lingokey.app` must be registered for both bundle IDs).
4. Run the **LingoKey** scheme on an iOS 18+ **physical device** for system translation and keyboard testing (the Simulator lacks Apple's Translation framework; the phrasebook and UI can still be checked where the extension is supported).
5. Enable the keyboard: Settings → General → Keyboard → Keyboards → Add New Keyboard → **LingoKey**. Turn on **Allow Full Access** only if you want clipboard features or keyboard history writing. Then, in any text field, switch keyboards with the globe key (or long-press the globe) until **LingoKey** appears.
6. Run tests with Product → Test (⌘U) or the `xcodebuild` command in [docs/TESTING.md](docs/TESTING.md).

Full instructions and troubleshooting: [docs/SETUP.md](docs/SETUP.md).
CI/upload instructions: [docs/GITHUB_ACTIONS.md](docs/GITHUB_ACTIONS.md).

---

## Validation commands and results

Local core validation runs from a copy of the repo at an ASCII temp path (`C:\Users\x2\AppData\Local\Temp\lk_validate\LingoKey`, WSL path `/mnt/c/Users/x2/AppData/Local/Temp/lk_validate/LingoKey`) using Swift 6.4.2 at `/opt/swift-6.4.2/usr/bin/swift` on Ubuntu-26.04 (WSL2, x86_64).

| Command | Result |
| --- | --- |
| `swift test` | Executed **82 tests, 0 failures** |
| `swift build -c release --product LingoKeyBench` | Build complete |
| `swiftc -frontend -parse -swift-version 5 <each Swift file>` | 55/55 parsed, 0 failures (syntax only; does not resolve Apple-only imports) |
| `python Scripts/generate_xcodeproj.py` | Regenerated project + shared scheme (deterministic) |
| `python Scripts/validate_project.py` | **740 checks passed** (dangling refs, group paths, target membership, embed phase, deps, build settings, plist/entitlement consistency, scheme, privacy manifests, icon) |
| GitHub Actions `core` job | `swift test` + release benchmark on the CI runner |
| GitHub Actions `ios` job | Simulator build + hosted tests (`** TEST SUCCEEDED **`), xcresult artifact |
| GitHub Actions `unsigned-ipa` job | `** ARCHIVE SUCCEEDED **`, unsigned IPA artifact |

These checks are **not** a substitute for testing on a physical device. Details and exact outputs: [docs/TESTING.md](docs/TESTING.md).
Performance numbers and caveats: [docs/PERFORMANCE.md](docs/PERFORMANCE.md).

---

## Documentation

- [docs/SETUP.md](docs/SETUP.md) — exact Xcode/device setup, keyboard enablement, Full Access meaning, troubleshooting.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — targets, modules, data flow, threading, storage, privacy boundaries.
- [docs/TRANSLATION_ENGINES.md](docs/TRANSLATION_ENGINES.md) — engine protocol, registry scoring, adapters, phrasebook, model pack manager, known gaps.
- [docs/LICENSING.md](docs/LICENSING.md) — verified third-party license facts, excluded NLLB (CC-BY-NC-4.0), dataset CC0-1.0, icon provenance.
- [docs/PRIVACY.md](docs/PRIVACY.md) — data flows, no-logs policy, clipboard behavior, Full Access, retention/deletion, App Privacy answers.
- [docs/TESTING.md](docs/TESTING.md) — tests, commands, actual results, what remains unrun, CI workflow.
- [docs/PERFORMANCE.md](docs/PERFORMANCE.md) — what was measured (Linux core microbenchmarks), raw numbers, what was not measured (everything on iOS).
- [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) — implemented / incomplete / unverified checklist.
- [docs/GITHUB_ACTIONS.md](docs/GITHUB_ACTIONS.md) — uploading to GitHub and building via Actions (simulator build/tests; signing notes for device builds).

---

## License and asset notes

- No third-party Swift packages, neural weights, or runtimes are bundled.
- **NLLB (CC-BY-NC-4.0) and other restrictively licensed or unverified assets are intentionally excluded.**
- `Shared/Core/Resources/phrasebook.json` is project-authored and released under **CC0-1.0**; it has **not** been validated by native speakers (Iraqi Arabic entries are experimental).
- The app icon is an original generated raster; the only third-party images are MIT-licensed flag images from FlagKit (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)). No third-party fonts are shipped.
- © 2026 Hussein Ali Al-Jabouri / حسين علي الجبوري.
- No source-code license has been chosen for the project itself; add one before publishing if desired. See [docs/LICENSING.md](docs/LICENSING.md).
