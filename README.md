# LingoKey

A free, offline-first, **user-initiated** translation app + custom iOS keyboard extension written in SwiftUI and UIKit.
It types in English and Arabic, translates only when you ask, ships no accounts/ads/analytics/paid APIs, and is honest about what each translation path can and cannot do.

> **Build status — read this first**
>
> This project was authored on Windows without Xcode, macOS, or an iOS Simulator. The following **were actually run** on 2026-12-18:
>
> | Check | Result |
> | --- | --- |
> | Core unit tests (`swift test`, Linux Swift 6.4.2 via WSL) | **77 tests, 0 failures** (0.788 s) |
> | Swift syntax parse of all 50 project Swift files (49 target files + `Benchmarks/LingoKeyBench.swift`; Linux `swiftc -frontend -parse`) | **0 failures** |
> | Core + keyboard translation state machine typecheck (Linux SwiftPM scratch target) | **Build complete** |
> | Release core microbenchmarks (`LingoKeyBench`, Linux x86_64 VM) | See [docs/PERFORMANCE.md](docs/PERFORMANCE.md) |
> | Xcode project structural validator (`Scripts/validate_project.py`) | **694 checks passed** |
>
> **Not run (impossible in this environment):** any `xcodebuild` build, iOS Simulator launch, iOS XCTest run, keyboard extension install, device signing/App Group provisioning, or real on-device performance measurement.
> The iOS-only code (`LingoKey/`, `LingoKeyKeyboard/`, `Shared/iOS/`, `LingoKeyTests/iOS/`) has **never been compiled by Xcode** yet. Expect to fix ordinary first-build compiler issues when you open it on a Mac; treat nothing iOS-side as verified until you run it.
>
> The project has **not** been uploaded to GitHub. A ready-to-use GitHub Actions workflow template is included at `.github/workflows/ios.yml` (see [docs/GITHUB_ACTIONS.md](docs/GITHUB_ACTIONS.md)).

---

## Does it translate all languages? No — here is the exact truth

| Context | Engine | What actually works | What does **not** work |
| --- | --- | --- | --- |
| **LingoKey app** | Apple system Translation framework (iOS 18+, physical device only) | General-purpose translation for language pairs Apple supports **on that device**, checked live with `LanguageAvailability`. Runs only when you tap **Translate**. May ask iOS to download a language pair. | Does not run in the Simulator. Does not work for pairs Apple does not support (e.g. Iraqi Arabic `ar-IQ` is not sent to Apple). No network calls in LingoKey's own code; iOS manages its own language resources. No tone control (Natural only). |
| **LingoKey app** | Bundled **Offline Phrasebook** | Exact lookup of **84 project-authored phrases** in English, Modern Standard Arabic, and experimental Iraqi Arabic (`en`, `ar`, `ar-IQ`), in either direction between those columns when the normalized text matches exactly. Works offline. | Not free-form translation. Not word-by-word. Returns an explicit "not in the offline phrasebook" error for anything else. Iraqi Arabic entries are experimental and **not validated by native speakers**. |
| **Keyboard extension** | Bundled **Offline Phrasebook** only | Same 84 exact phrases. Works without Full Access for typing and typed translation. | **No neural engine, no network, no Apple Translation framework, no free-form translation, no tone selection.** Typing layouts exist only for English and Arabic. |

The language catalog (`Shared/Core/Models/TranslationLanguage.swift`) lists 14 language IDs (English, Arabic, Iraqi Arabic, French, German, Spanish, Turkish, Russian, Chinese Simplified, Japanese, Korean, Italian, Portuguese, Hindi) so users can choose targets the system may support. **Being in the catalog is not a support claim** — the app queries the engine at runtime and shows explicit unavailable/needs-download/unsupported states.

**Bottom line:** this is not a universal offline translator. It gives you a real Apple system-translation path in the app (device-dependent), a small exact-phrase offline phrasebook (including experimental Iraqi Arabic) in both app and keyboard, and no fabricated results, fake downloads, or silent fallbacks.

---

## Features

**Host app (SwiftUI, iOS 18+):**
- 8 screens inside a root/tab container (`RootView`/`MainTabView`): Onboarding/Welcome, Home, Languages, Models & Packs, Library (History & Favorites), Settings, Privacy & Data, Help & Setup.
- Free: no StoreKit/IAP, no ads, no accounts, no telemetry, no paid APIs, no keys, no backend.
- Home translates on explicit tap, shows which engine actually handled the request, quality label/notices, and engine duration.
- History is **off by default**; favorites are explicit; both are local and clearable; delete-all removes history, favorites, and the in-memory cache.
- Engine status queried live; phrasebook shows real dataset byte size; model pack manager supports install/progress/cancel/retry/storage/remove with an injected downloader, but **no download URL and no downloader are configured** in this build (no fake download controls).

**Keyboard extension (`UIInputViewController`):**
- Fast main-thread typing path: insert/delete/shift/space/return/`123`/`#+=`/ABC/globe; no inference, JSON decoding, file I/O, or network on key taps.
- English QWERTY and Arabic layouts (RTL-aware), number and symbol pages, shift/caps, repeating backspace.
- Public `handleInputModeList(from:with:)` globe switching (uses `advanceToNextInputMode()` when no event is available); globe omitted when `needsInputModeSwitchKey == false`.
- Light/dark theme; adaptive height via an auto-layout constraint updated on width/state changes.
- Translation is async off the main thread through `TranslationManager` (actor) with cancellation, generation tokens, stale-result protection, and explicit errors.
- Clipboard is read **only** when the keyboard becomes active (if the user opted in to clipboard suggestions **and** Full Access is granted) or on an explicit toolbar clipboard tap. Suggestion banner is compact; deduplicated; dismissed when typing starts; result requires a tap; never monitors the clipboard continuously; never logs clipboard text.
- Typed translation uses selected source/target; Replace only when the source before the cursor is ≤120 characters and still matches at tap time; Replace does not save history; typing dismisses/cancels the panel; Copy requires Full Access and shows an explicit message otherwise.
- History from the keyboard is written off the main thread only on Insert/Copy, only when history is enabled, and requires Full Access (App Group write).

See [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) for the complete implemented vs incomplete vs unverified list.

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
│   ├── Core/                         # 77 SwiftPM/XCTest core tests
│   └── iOS/                          # App Group, prefs, NaturalLanguage, Apple engine tests (unrun)
├── Benchmarks/LingoKeyBench.swift    # Release microbenchmarks for the core
├── Scripts/
│   ├── generate_xcodeproj.py         # Regenerates LingoKey.xcodeproj deterministically
│   ├── validate_project.py           # Structural validator for pbxproj/scheme/plists/assets
│   └── generate_app_icon.py          # Original app icon generator (Pillow)
├── .github/workflows/ios.yml         # GitHub Actions template (not yet run on GitHub)
└── docs/                             # Setup, architecture, engines, licensing, privacy, testing, performance
```

---

## Quick start (on a Mac with Xcode 16 or later)

1. Copy the `LingoKey/` folder (it is the repo root) to your Mac.
2. Open `LingoKey.xcodeproj` in Xcode.
3. Select the **LingoKey** project → target **LingoKey** → *Signing & Capabilities* → choose your Team. Do the same for **LingoKeyKeyboard** (same Team; the App Group `group.com.lingokey.app` must be registered for both bundle IDs).
4. Run the **LingoKey** scheme on an iOS 18+ **physical device** for system translation and keyboard testing (the Simulator lacks Apple's Translation framework; the phrasebook and UI can still be checked where the extension is supported).
5. Enable the keyboard: Settings → General → Keyboard → Keyboards → Add New Keyboard → **LingoKey**. Turn on **Allow Full Access** only if you want clipboard features or keyboard history writing.
6. Run tests with Product → Test (⌘U) or the `xcodebuild` command in [docs/TESTING.md](docs/TESTING.md).

Full instructions and troubleshooting: [docs/SETUP.md](docs/SETUP.md).
CI/upload instructions: [docs/GITHUB_ACTIONS.md](docs/GITHUB_ACTIONS.md).

---

## Validation commands and results (2026-12-18)

Commands were run from a copy of `LingoKey/` at an ASCII temp path (`C:\Users\x2\AppData\Local\Temp\lk_validate\LingoKey`, WSL path `/mnt/c/Users/x2/AppData/Local/Temp/lk_validate/LingoKey`) using Swift 6.4.2 at `/opt/swift-6.4.2/usr/bin/swift` on Ubuntu-26.04 (WSL2, x86_64).

| Command | Result |
| --- | --- |
| `swift test` | Executed **77 tests, 0 failures**, 0.788 s (final fresh-copy Linux x86_64 rerun; earlier runs 0.665–0.857 s) |
| `swift build -c release --product LingoKeyBench` | Build complete (24.46 s) |
| `swiftc -frontend -parse -swift-version 5 <each Swift file>` | 50/50 parsed, 0 failures (49 target files + benchmark; syntax only; does not resolve Apple-only imports) |
| Scratch SwiftPM typecheck of `Shared/Core` + `KeyboardTranslationController.swift` | Build complete (9.93 s) |
| `python Scripts/generate_xcodeproj.py` | Regenerated project + shared scheme (deterministic) |
| `python Scripts/validate_project.py` | **694 checks passed** (dangling refs, group paths, target membership, embed phase, deps, build settings, plist/entitlement consistency, scheme, privacy manifests, icon) |
| `swiftc -frontend -parse` on iOS test files (`LingoKeyTests/iOS/*.swift`) | Parsed (included in the 50) |

These checks are **not** a substitute for an Xcode build. Details and exact outputs: [docs/TESTING.md](docs/TESTING.md).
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
- The app icon is an original generated raster; no third-party artwork or fonts are shipped.
- No source-code license has been chosen for the project itself; add one before publishing if desired. See [docs/LICENSING.md](docs/LICENSING.md).
