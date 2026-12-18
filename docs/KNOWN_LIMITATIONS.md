# Known Limitations & Implementation Status

This file is deliberately blunt. It separates what was tested from what was only written, and lists what is missing.

## 1. Verification status (2026-12-18)

### Actually run and passed
- **GitHub Actions CI** on the public repo (https://github.com/jepthoniq/LingoKey): all three jobs green in run [50281194163](https://github.com/jepthoniq/LingoKey/actions/runs/50281194163) (core tests, iOS Simulator build + hosted tests, unsigned IPA). In run [50279824987](https://github.com/jepthoniq/LingoKey/actions/runs/50279824987), 94 hosted test cases passed (77 core + 17 iOS) with `** TEST SUCCEEDED **`, and the device archive succeeded.
- **Linux core unit tests**: 77 XCTest methods, 0 failures, Swift 6.4.2 on WSL2 Ubuntu 26.04 x86_64 (including after the Arabic UI localization).
- **Swift syntax parse**: all 52 project Swift files parsed by Linux `swiftc -frontend -parse -swift-version 5` (syntax only).
- **Release core benchmarks** built and run on Linux (numbers in [PERFORMANCE.md](PERFORMANCE.md)).
- **Xcode project structural validation**: `Scripts/validate_project.py` (710 checks: parse of pbxproj, IDs unique/reachable, group paths resolve to files on disk, target source/resource membership exactly matches the directory scan, embed phase + dependencies, build settings, plist/entitlements consistency, App Group IDs match `AppStorageLocation`, shared scheme XML, Privacy manifests, asset catalog and 1024×1024 RGB PNG icon header).
- **Icon generation**: original PNG produced by `Scripts/generate_app_icon.py`.

### Verified in CI, but not on a physical device
- The iOS app, keyboard extension, and iOS test bundle compile under Xcode 27.1 and the hosted tests pass on the iOS 27.1 Simulator.
- The device archive succeeds without signing and produces `Payload/LingoKey.app` with the embedded keyboard extension.
- **Not yet verified:** installing on a real device (the IPA is unsigned and must be re-signed), App Group provisioning on device, Apple Translation on a real device, keyboard activation/Full Access/clipboard/haptics behavior, VoiceOver/Dynamic Type, iPad and landscape layout, and on-device performance. The Arabic UI has not been visually reviewed on a device or Simulator screenshot yet.

## 2. Product limitations (by design / current scope)

| Area | Limitation |
| --- | --- |
| General translation coverage | Only Apple's system Translation in the app (physical iOS 18+ devices, Apple-supported pairs, may need iOS download). No bundled neural MT. Language catalog has 14 IDs; actual per-pair support is dynamic and may be unavailable. |
| Keyboard translation | Phrasebook only: 84 exact phrases, Natural tone, en/ar/ar-IQ. **No free-form translation, no neural engine, no network, no Apple Translation, no other languages.** |
| Phrasebook | Exact match only (case/diacritic/punctuation-normalized), never word-by-word or fuzzy. Not comprehensive. Not validated by native speakers; **Iraqi Arabic is experimental** and auto-detection never selects it. Some `ar` and `ar-IQ` strings are identical; an `ar ↔ ar-IQ` request may return identical text when the dataset rows match. |
| Tones | Only `.natural` is supported by both shipped engines. Casual/formal/slang/literal are rejected with an explicit "style unsupported" error; no engine fakes tone support. |
| Keyboard languages/layouts | Only English QWERTY and Arabic layouts (letters/numbers/symbols/diacritics). No other language layouts, no emoji key/page, no predictive text, no autocorrect, no swipe typing. |
| UI localization | The app UI and keyboard chrome are Arabic-only (hardcoded Arabic strings, RTL layout; no localization catalogs, no English UI). Translated content keeps its own direction. Other UI languages are not implemented. |
| Model packs | `ModelManager` supports install/progress/cancel/retry/remove with an injected downloader, but no downloader or download URL is configured and no downloadable packs exist. The Models screen has no fake progress/download controls. |
| Networks/accounts/sync | None. No iCloud sync, no backup of history/favorites, no cross-device sync. |
| iPad / orientations | `TARGETED_DEVICE_FAMILY = "1,2"` (iPhone + iPad) is declared, but iPad layout and landscape appearance are not specifically tested. Keyboard height/width metrics are computed from bounds; verify on device. |

## 3. Incomplete / known likely issues to check on device

1. **Compilation and hosted tests are verified in CI** (Xcode 27.1, iOS 27.1 Simulator). Remaining risks are runtime/device behavior:
   - `SystemTranslationEngineTests` on a physical device expects `.ready` from `availability()` and `.unavailable` for `ar-IQ`; the Simulator path expects `.unavailable`. All passed in CI on the Simulator, but the physical-device branch has not executed.
   - `SharedPreferencesTests` passed on the Simulator using the throwaway suite when the App Group container is unavailable; behavior inside the real App Group on device is unverified.
2. **Result panel error text**: `KeyboardResultPanelView` uses a fixed 112 pt panel height with error message `numberOfLines = 3` plus badge. Some long error messages (e.g., Full Access explanation, changed-text Replace cancellation) may truncate or wrap awkwardly on smaller widths. Needs visual testing and possible layout adjustment.
3. **Keyboard height constraint**: adaptive height uses a `view.heightAnchor` constraint updated from `KeyboardMetrics.totalHeight(...)` and `view.safeAreaInsets.bottom`. Verify on devices with home indicator, in landscape, and with the banner/panel visible. `allowsSelfSizing` is not used.
4. **Backspace repeat timers**: block-based `Timer` added to `RunLoop.main` in `.common` mode with `[weak self]`. Verify repeat cadence, touch cancellation, and no retain cycle on device. Behavior while panel visible: initial backspace press dismisses the panel; subsequent repeats only delete.
5. **Clipboard on device**: `UIPasteboard.general.string` in a keyboard extension requires Full Access. iOS may display system paste permission prompts; the flow has not been tested. Suggestion dedupe `lastHandledClipboardFingerprint` is in-memory only, so after keyboard process restart the same clipboard may be suggested again at next activation.
6. **Clipboard suggestion policy vs. actual translation**: suggestions require `ClipboardSuggestionPolicy.evaluate` to return `.suggest` based on detected language and target. For Arabic-script clipboard text, detection maps to `ar`; the suggestion is shown if `ar != target`, even if the phrase is not in the phrasebook; tapping then shows an explicit phrasebook-limited result/error. That is intentional honesty, not a translation failure.
7. **Apple Translation flow**: `.translationTask` runs via coordinator configuration; same-pair repeat calls `invalidate()`. Needs verification on a physical iOS 18+ device including first-time language download prompt, cancellation, navigation away (`reset()` call in HomeView on disappear), and error wording from Apple's framework. `SystemTranslationEngine` is unavailable on Simulator by design.
8. **App Group fallback**: without the shared container entitlement, app and keyboard each fall back to their own local storage (settings in `.standard`, library in local Application Support). So keyboard and app could diverge if provisioning is wrong. Entitlements declare `group.com.lingokey.app`.
9. **Project regeneration resets signing**: `Scripts/generate_xcodeproj.py` rewrites `project.pbxproj` with `DEVELOPMENT_TEAM = ""`; do not regenerate after setting your Team unless you re-apply it.
10. **Single app icon entry**: `AppIcon.appiconset/Contents.json` uses one universal 1024×1024 iOS-marketing/dark? (single-size universal) entry. Xcode 16 accepts single-size 1024; if your Xcode version/asset compiler complains, add the missing sizes. Icon is RGB without alpha as required.
11. **`KeyboardLayoutProvider.layout` allocates a fresh layout spec** each call. Fine for page/shift/language changes; do not call it inside per-character insertion. The one reload per shift-consume for one-shot uppercase English letters is deliberate but could be optimized later.
12. **Haptics**: uses `UIImpactFeedbackGenerator`/`UISelectionFeedbackGenerator`; actual feel and whether the system honors them must be checked on device.
13. **Accessibility**: buttons/keys have accessibility labels from key labels, but VoiceOver navigation, Dynamic Type on app screens, and switch control have not been audited on device.
14. **No source-code LICENSE file**: choose one before publishing; dataset is CC0-1.0. No third-party dependencies/weights/fonts ship.
15. **GitHub/CI**: CI is green for core tests, Simulator build/tests, and the unsigned device archive. No signed device IPA pipeline is included; the unsigned IPA must be re-signed and free Apple IDs generally cannot provision App Groups.
16. **Performance unknown on iOS**: Linux benchmark numbers do not predict keyboard/device latency; see [PERFORMANCE.md](PERFORMANCE.md).

## 4. Explicitly not implemented

- Neural machine translation of any kind; NLLB or other model weights; download server or model CDN; inference runtime; tokenizer assets; language packs.
- Real model-pack downloads/progress (manager plumbing + tests exist using an injected fake downloader in core tests, but production has no downloader/URLs).
- Auto-translate while typing, background clipboard monitoring, clipboard history, keystroke logging, translation logging, analytics, crash reporting, ads, accounts, IAP/paywalls, paid APIs.
- Free-form translation in the keyboard extension; additional keyboard languages/layouts; emoji keyboard; predictive text/autocorrect/swipe.
- Sync/backup, iPad-specific UI, additional UI languages, App Store metadata/screenshots, TestFlight/App Store submission configuration, signed IPA workflow.
- Native-speaker review/validation of the phrasebook or dialect accuracy.
