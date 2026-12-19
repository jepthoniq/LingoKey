# Known Limitations & Implementation Status

This file is deliberately blunt. It separates what was tested from what was only written, and lists what is missing.

## 1. Verification status (2026-12-19)

### Actually run and passed
- **GitHub Actions CI** on the public repo (https://github.com/jepthoniq/LingoKey): all three jobs green in the last verified run [50521611313](https://github.com/jepthoniq/LingoKey/actions/runs/50521611313) at commit `f4c55f0` (core tests, iOS Simulator build + hosted tests, unsigned IPA), with 108 hosted test cases passing (87 core + 21 iOS) in 13 suites, including the full-text bubble, once-only/on-demand clipboard, wheel picker layout tests, day/night appearance, and the ة key beside ك. Physical-device behavior remains unverified.
- **Linux core unit tests**: 87 XCTest methods, 0 failures, Swift 6.4.2 on WSL2 Ubuntu 26.04 x86_64 (including Lingva engine, multi-engine fallback, auto-detect source, and the Arabic last-row changes).
- **Swift syntax parse**: all 58 Swift files (57 project files + benchmark) parsed by Linux `swiftc -frontend -parse -swift-version 5` (syntax only).
- **Release core benchmarks** built and run on Linux earlier (numbers in [PERFORMANCE.md](PERFORMANCE.md); not rerun for the latest changes).
- **Xcode project structural validation**: `Scripts/validate_project.py` (782 checks: parse of pbxproj, IDs unique/reachable across 203 objects, group paths resolve to files on disk, target source/resource membership exactly matches the directory scan, embed phase + dependencies, build settings, plist/entitlements consistency, App Group IDs match `AppStorageLocation`, shared scheme XML, Privacy manifests, asset catalog and 1024×1024 RGB PNG icon header).
- **Icon generation**: original PNG produced by `Scripts/generate_app_icon.py`.

### Verified in CI, but not on a physical device
- The iOS app, keyboard extension, and iOS test bundle compiled under Xcode 27.1 at commit `f4c55f0` and the hosted tests passed on the iOS 27.1 Simulator (108 cases in 13 suites, 0 failures), including the scrollable full-text bubble, persisted once-only/on-demand clipboard logic, and the wheel picker layout tests.
- The device archive succeeds without signing and produces `Payload/LingoKey.app` with the embedded keyboard extension.
- **Not yet verified:** installing on a real device (the IPA is unsigned and must be re-signed), App Group provisioning on device, Apple Translation on a real device, keyboard activation/Full Access/clipboard/haptics behavior, the full-text bubble's internal scrolling/legibility and the once-only automatic clipboard + on-demand translation key flow on a real keyboard, the wheel language picker's visual layout/scroll/touch/VoiceOver behavior, Lingva fallback/auto-detect on a real device, VoiceOver/Dynamic Type, iPad and landscape layout, and on-device performance. The Arabic UI and picker have not been visually reviewed on a device or Simulator screenshot yet.

## 2. Product limitations (by design / current scope)

| Area | Limitation |
| --- | --- |
| General translation coverage | Google's public keyless endpoint (multilingual, network required) with a keyless Lingva public-instance fallback when Google fails, plus Apple's system Translation in the app (physical iOS 18+ devices, Apple-supported pairs, may need iOS download). Both web endpoints are unofficial/public and may change, rate-limit, or be blocked; Lingva's default public instance can be slow or offline. No bundled neural MT. Language catalog has 13 IDs; actual per-pair support is dynamic. |
| Keyboard translation | With Full Access: Google (network) for normal pairs, Lingva as explicit fallback, and the phrasebook for exact offline matching; source can be auto-detected. Without Full Access: phrasebook only (84 exact phrases, Natural tone, en/ar) and no network. The toolbar language pills open a custom keyboard-height two-column picker (`تغيير اللغة`) with auto-detect source row, edge fade, and swap/confirm controls. No tone selection, no Apple Translation in the keyboard. |
| Phrasebook | Exact match only (case/diacritic/punctuation-normalized), never word-by-word or fuzzy. Not comprehensive. Not validated by native speakers. |
| Tones | Only `.natural` is supported by the shipped engines. Casual/formal/slang/literal are rejected with an explicit "style unsupported" error; no engine fakes tone support. |
| Keyboard languages/layouts | Only English QWERTY and Arabic layouts (letters/numbers/symbols/diacritics). The language picker lists the full catalog plus auto-detect, but typing layouts for other languages do not exist. No emoji key/page, no predictive text, no autocorrect, no swipe typing. |
| Keyboard language picker | Custom UIKit overlay with two snapping `UIScrollView` wheels, fixed center highlight, gradient edge fade, and auto-swap collision logic; compiled/tested only through Xcode CI and not yet visually or physically verified on a device. |
| UI localization | The app UI and keyboard chrome are Arabic-only (hardcoded Arabic strings, RTL layout; no localization catalogs, no English UI). Translated content keeps its own direction. Other UI languages are not implemented. |
| Model packs | `ModelManager` supports install/progress/cancel/retry/remove with an injected downloader, but no downloader or download URL is configured and no downloadable packs exist. The Models screen has no fake progress/download controls. |
| Networks/accounts/sync | No accounts or sync. Google/Lingva translation uses the network (keyboard: Full Access required); there is no LingoKey server. No iCloud sync, no backup of history/favorites, no cross-device sync. |
| iPad / orientations | `TARGETED_DEVICE_FAMILY = "1,2"` (iPhone + iPad) is declared, but iPad layout and landscape appearance are not specifically tested. Keyboard height/width metrics are computed from bounds; verify on device. |

## 3. Incomplete / known likely issues to check on device

1. **Compilation and hosted tests are verified in CI** (Xcode 27.1, iOS 27.1 Simulator). Remaining risks are runtime/device behavior:
   - `SystemTranslationEngineTests` on a physical device expects `.ready` from `availability()` and `.unavailable` ; the Simulator path expects `.unavailable`. All passed in CI on the Simulator, but the physical-device branch has not executed.
   - `SharedPreferencesTests` passed on the Simulator using the throwaway suite when the App Group container is unavailable; behavior inside the real App Group on device is unverified.
2. **Result panel error text**: `KeyboardResultPanelView` uses a fixed 112 pt panel height with error message `numberOfLines = 3` plus badge. Some long error messages (e.g., Full Access explanation, changed-text Replace cancellation) may truncate or wrap awkwardly on smaller widths. Needs visual testing and possible layout adjustment.
3. **Keyboard height constraint**: adaptive height uses a `view.heightAnchor` constraint updated from `KeyboardMetrics.totalHeight(...)` and `view.safeAreaInsets.bottom`. Verify on devices with home indicator, in landscape, and with the banner/panel visible. `allowsSelfSizing` is not used.
4. **Backspace repeat timers**: block-based `Timer` added to `RunLoop.main` in `.common` mode with `[weak self]`. Verify repeat cadence, touch cancellation, and no retain cycle on device. Behavior while panel visible: initial backspace press dismisses the panel; subsequent repeats only delete.
5. **Clipboard on device**: `UIPasteboard.general.string` in a keyboard extension requires Full Access. iOS may display system paste permission prompts; the flow has not been tested. Automatic repeat prevention persists only the handled pasteboard `changeCount` integer in extension-local `UserDefaults`, so the same copied change is not auto-translated again after keyboard close/reopen or extension relaunch. The translation key's on-demand path, cached-bubble retention, and the full-text bubble layout/scroll behavior still need physical-device verification.
6. **Clipboard translation**: with Full Access, eligible copied text is translated automatically once per pasteboard change and shown in a display-only bubble; copied text in the target language is translated back into the source language (bidirectional), and auto-detect source translates into the target. Reopening the keyboard with the same copied change does not auto-translate again; tapping the translation key shows the cached bubble or translates the current clipboard on demand. The bubble wraps the complete translation without ellipsis and scrolls internally when it exceeds the available height above the key. If Google and Lingva are both unreachable, the bubble shows the explicit error; without Full Access the phrasebook is the only engine. The bubble is not inserted or copied automatically.
7. **Language picker runtime**: `KeyboardLanguagePickerView` uses custom scroll-snap wheels, masks, and a fixed highlight; check row pitch, fade density, tap/drag feel, auto-detect collision/swap rules, VoiceOver modal focus, light/dark colors, and iPad/landscape sizing on device. If the picker is open, clipboard activation/change handling and translation bubbles are intentionally suppressed until it closes.
8. **Lingva public instance**: default host `https://lingva.ml` is a third-party free instance with no SLA. It may be rate-limited, moved, or offline; failures are explicit and no result is fabricated. Auto-detect relies on `NaturalLanguageDetector`/heuristics and can misidentify short text.
9. **Apple Translation flow**: `.translationTask` runs via coordinator configuration; same-pair repeat calls `invalidate()`. Needs verification on a physical iOS 18+ device including first-time language download prompt, cancellation, navigation away (`reset()` call in HomeView on disappear), and error wording from Apple's framework. `SystemTranslationEngine` is unavailable on Simulator by design.
10. **App Group fallback**: without the shared container entitlement, app and keyboard each fall back to their own local storage (settings in `.standard`, library in local Application Support). So keyboard and app could diverge if provisioning is wrong. Entitlements declare `group.com.lingokey.app`.
11. **Project regeneration resets signing**: `Scripts/generate_xcodeproj.py` rewrites `project.pbxproj` with `DEVELOPMENT_TEAM = ""`; do not regenerate after setting your Team unless you re-apply it.
12. **Single app icon entry**: `AppIcon.appiconset/Contents.json` uses one universal 1024×1024 iOS-marketing/dark? (single-size universal) entry. Xcode 16 accepts single-size 1024; if your Xcode version/asset compiler complains, add the missing sizes. Icon is RGB without alpha as required.
13. **`KeyboardLayoutProvider.layout` allocates a fresh layout spec** each call. Fine for page/shift/language changes; do not call it inside per-character insertion. The one reload per shift-consume for one-shot uppercase English letters is deliberate but could be optimized later.
14. **Haptics**: uses `UIImpactFeedbackGenerator`/`UISelectionFeedbackGenerator`; actual feel and whether the system honors them must be checked on device.
15. **Accessibility**: buttons/keys have accessibility labels from key labels, but VoiceOver navigation, Dynamic Type on app screens, and switch control have not been audited on device.
16. **No source-code LICENSE file**: choose one before publishing; dataset is CC0-1.0. No third-party dependencies/weights/fonts ship.
17. **GitHub/CI**: CI is green for core tests, Simulator build/tests, and the unsigned device archive. No signed device IPA pipeline is included; the unsigned IPA must be re-signed and free Apple IDs generally cannot provision App Groups.
18. **Performance unknown on iOS**: Linux benchmark numbers do not predict keyboard/device latency; see [PERFORMANCE.md](PERFORMANCE.md).

## 4. Explicitly not implemented

- Neural machine translation of any kind; NLLB or other model weights; download server or model CDN; inference runtime; tokenizer assets; language packs.
- Real model-pack downloads/progress (manager plumbing + tests exist using an injected fake downloader in core tests, but production has no downloader/URLs).
- Auto-translate while typing, background clipboard monitoring, clipboard history, keystroke logging, translation logging, analytics, crash reporting, ads, accounts, IAP/paywalls, paid translation APIs.
- Additional keyboard languages/layouts; emoji keyboard; predictive text/autocorrect/swipe.
- Sync/backup, iPad-specific UI, additional UI languages, App Store metadata/screenshots, TestFlight/App Store submission configuration, signed IPA workflow.
- Native-speaker review/validation of the phrasebook or dialect accuracy.
