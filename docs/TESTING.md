# Testing & Verification

This file separates **what was actually executed** (with dates, environment, and raw results) from **what still must be run on a Mac/device**.

## 1. Verified vs. unverified at a glance

| Layer | How verified | Result | Date |
| --- | --- | --- | --- |
| SwiftPM core package + core tests (`Shared/Core`, `LingoKeyTests/Core`) | `swift test` on Linux x86_64 (WSL2 Ubuntu 26.04, Swift 6.4.2) | **87 tests, 0 failures** | 2026-12-19 |
| Syntax of all Swift files (project + benchmark) | `swiftc -frontend -parse -swift-version 5` per file | **61/61 parsed, 0 failures** (syntax only) | 2026-12-19 |
| Core benchmark | `swift build -c release --product LingoKeyBench` + run binary | Build complete; results in [PERFORMANCE.md](PERFORMANCE.md) | 2026-12-18 |
| Xcode project structure | `python Scripts/validate_project.py` | **792 checks passed** across 206 reachable objects | 2026-12-19 |
| Workflow YAML + shell syntax + docs links | Temp Python/PyYAML helper + WSL `bash -n` | **96 checks passed** | 2026-12-19 |
| App target, keyboard extension target, iOS-only code | GitHub Actions `ios` job: Xcode 27.1 Simulator build (run [50531070853](https://github.com/jepthoniq/LingoKey/actions/runs/50531070853)) | **Build succeeded** | 2026-12-19 |
| iOS tests (87 core + 25 iOS hosted XCTest methods) | GitHub Actions `ios` job: `xcodebuild test` | **112 test cases passed** (87 core + 25 iOS) in 14 suites, `** TEST SUCCEEDED **` | 2026-12-19 |
| Device archive + unsigned IPA | GitHub Actions `unsigned-ipa` job | **`** ARCHIVE SUCCEEDED **`**, artifact uploaded (`LingoKey-unsigned.ipa` with embedded `LingoKeyKeyboard.appex`) | 2026-12-19 |
| Lingva fallback, auto-detect source, keyboard language picker | GitHub Actions run [50500662863](https://github.com/jepthoniq/LingoKey/actions/runs/50500662863) at commit `f25df82` + local validators | **CI build/tests passed** (104 hosted cases); picker/Lingva/auto-detect still **unverified on a physical device** | 2026-12-19 |
| Full-text clipboard bubble (internal scroll, no ellipsis) + automatic clipboard translation once per pasteboard change with on-demand translation key | GitHub Actions run [50502813061](https://github.com/jepthoniq/LingoKey/actions/runs/50502813061) at commit `5224b76` + local checks | **CI build/tests passed** (104 hosted cases); **physical-device scroll/clipboard behavior pending** | 2026-12-19 |
| Wheel picker row layout (explicit constraints, visible language names, selected row centered on the pill) + day/night appearance setting + ة beside ك in the Arabic middle row | GitHub Actions run [50531070853](https://github.com/jepthoniq/LingoKey/actions/runs/50531070853) at commit `5e1d025` + local checks | **CI build/tests passed** (112 hosted cases, 14 suites); **physical-device picker/appearance behavior pending** | 2026-12-19 |
| Physical-device install/signing, Apple Translation on device, keyboard activation on device, UI/accessibility/iPad/landscape review, on-device performance | No device or signing identity available | **NOT VERIFIED** | — |

> The Xcode build and hosted tests are verified in CI (most recently run [50531070853](https://github.com/jepthoniq/LingoKey/actions/runs/50531070853) at commit `5e1d025`, 3/3 jobs green). Static checks and Linux core tests do not prove behavior on a physical device.

## 2. Test inventory

### Core tests (`LingoKeyTests/Core/`, 87 XCTest methods, passed on Linux)

| File | Coverage areas |
| --- | --- |
| `TestSupport.swift` | Shared fixtures/helpers (temporary directories, sample requests, fake engines, timeout-safe mock engine, etc.) |
| `PhrasebookEngineTests.swift` | Dataset decode/validation, bundled resource loading + real byte size, exact hits both directions, misses → `.phraseNotFound`, limited/experimental notices, style rejection, lazy loading behavior |
| `EngineRegistryTests.swift` | Live capability/availability reporting per pair, unsupported pairs, scoring, route ordering, `selectRoute`, preferred-engine handling, download-needed route usability |
| `GoogleTranslationEngineTests.swift` | Google endpoint URL/response parsing, explicit HTTP/parse/style errors, capability claims; Lingva path encoding/JSON parsing and explicit HTTP failure |
| `TranslationManagerTests.swift` | Explicit and auto-detected source language, approximate detection notice, same-language rejection, routing/errors (preferred unavailable, style unsupported, engine unavailable), multi-engine fallback with `.fallbackEngine`, forced-engine no-fallback, all-failing primary-error reporting, cancellation, stale-result protection, debounce option, timeout, in-memory cache behavior/clear |
| `TranslationLibraryTests.swift` | History opt-in (nil when disabled), limit 200, ordering, favorites add/dedupe/remove/clear, history remove/clear, delete all, persistence reload/atomic write/flush |
| `ModelManagerTests.swift` | Bundled pack always installed, unknown pack errors, no download source with `downloader == nil`, mock download progress/install/state manifest persistence, cancel, retry, failure, remove, storage accounting |
| `TextUtilitiesTests.swift` | Direction + Arabic script ranges, normalization (harakat/tatweel/case/punctuation/whitespace), source extraction/limit, clipboard policy decisions (empty/too short/long/URL/duplicate/same target/pair unsupported), fingerprint, shift state machine (one-shot/double-tap caps), keyboard layouts for English/Arabic pages, shifted variants, RTL row ordering and Arabic last-row letters (`ء ظ ط ذ د ز ر و ى`), globe key presence, mode-key labels |

Run command (from `LingoKey/`):

```bash
swift test
```

Actual output tail from a fresh-copy rerun after adding the Lingva engine, auto-detect source, and the keyboard language picker (2026-12-19):

```
Test Suite 'All tests' passed
	 Executed 87 tests, with 0 failures (0 unexpected) in 1.253 (1.253) seconds
```

Environment: `/opt/swift-6.4.2/usr/bin/swift`, WSL2 Ubuntu 26.04, x86_64; copied to an ASCII temp path (`/mnt/c/Users/x2/AppData/Local/Temp/lk_validate/LingoKey`) before running.

Timings vary by run (observed 0.665–1.358 s) and are not a performance claim.

### iOS-only tests (`LingoKeyTests/iOS/`, 25 XCTest methods, all verified in CI)

| File | Methods | Intended coverage |
| --- | --- | --- |
| `SharedPreferencesTests.swift` | 6 | Fresh suite defaults (including appearance follows the system), round-trip persistence across instances (including forced dark appearance), unrelated keys untouched, clearing preferred engine removes key, reset defaults, only known `lingokey.settings.*` keys written with short values (no text content) |
| `AppStorageLocationTests.swift` | 4 | App Group identifier constant matches entitlements, file paths inside `LingoKeyData`, shared container reporting consistency, `TranslationLibrary` round-trip in host app storage |
| `SystemTranslationEngineTests.swift` | 4 | Engine metadata/capabilities (natural-only, not keyboard-usable), direct `translate` refuses with `.systemSessionRequired`, Simulator reports explicit unavailability / device base availability ready |
| `NaturalLanguageDetectorTests.swift` | 3 | Empty/whitespace → nil, English detection, Arabic script maps to `ar` |
| `KeyboardWheelLayoutTests.swift` | 4 | Leading row shows the flag before a non-empty, in-bounds language name; trailing row shows the name before the flag; long names stay inside the row; the selected wheel row lines up with the fixed highlight pill |
| `TranslationBubbleLayoutTests.swift` | 4 | Short text keeps the minimum bubble width; long text uses the full available width; the width is not stuck after an earlier height measurement at a narrow width; height grows with text length |

Verified total in run [50531070853](https://github.com/jepthoniq/LingoKey/actions/runs/50531070853) (commit `5e1d025`): **112 hosted test cases passed** (87 core + 25 iOS) in 14 suites, 0 failures, with `** TEST SUCCEEDED **`. Earlier verified runs: [50502813061](https://github.com/jepthoniq/LingoKey/actions/runs/50502813061) (`5224b76`, 104 cases), [50500662863](https://github.com/jepthoniq/LingoKey/actions/runs/50500662863) (`f25df82`, 104 cases), and [50363539682](https://github.com/jepthoniq/LingoKey/actions/runs/50363539682) (`63766d2`, 99 cases). Runs `50513920279`, `50516374407`, and `50518651074` failed only on the new wheel alignment test while its scroll-offset timing was being fixed; `f4c55f0` (run `50521611313`) was the first green run with it. Run `50523550208` (`6f39be3`) then passed after all source comments were removed, and `5e1d025` (run `50531070853`) is the latest green run with the full-width translation bubble.

Command used by CI (adapt the simulator name locally):

```bash
xcodebuild test \
  -project LingoKey.xcodeproj \
  -scheme LingoKey \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -configuration Debug
```

Choose a simulator that exists in your Xcode (`xcrun simctl list devices available`). On Simulator, Apple's Translation framework is unavailable by design; the test expects that explicit unavailability.

## 3. Static checks actually run

### Syntax parse (all Swift files)

```bash
swiftc -frontend -parse -swift-version 5 <file.swift>
```

Run over every Swift file under `LingoKey/`, `LingoKeyKeyboard/`, `LingoKeyTests/`, `Shared/`, and `Benchmarks/` (58 files: 57 project files + the benchmark):

```
PARSED=61 FAILED=0
```

What this proves: no syntax errors. What it does **not** prove: type correctness, availability of Apple-only APIs, protocol conformance, concurrency diagnostics, or linking. It was also run on all iOS-only Swift files.

### Scratch typecheck of keyboard translator + core

A temporary SwiftPM target (`KeyTypecheck`, not part of the delivered repo) earlier compiled the then-12 `Shared/Core/**/*.swift` files together with `LingoKeyKeyboard/KeyboardTranslationController.swift` using Swift 6.4.2:

```
Build complete! (9.93 secs)
```

`AppStorageLocation.swift` and `SharedPreferences.swift` were removed from that scratch target because `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)` is Apple-platform-only and cannot typecheck on Linux. That scratch check was **not** rerun after adding `LingvaTranslationEngine.swift`, auto-detect, or the picker; no UIKit/SwiftUI/NaturalLanguage/Translation files are typechecked on Linux.

### Xcode project structural validator

```bash
python Scripts/generate_xcodeproj.py
python Scripts/validate_project.py
```

Actual output (repeated after splitting the picker wheel into its own file and adding the wheel layout tests):

```
Wrote LingoKey.xcodeproj\project.pbxproj (60198 bytes)
Wrote LingoKey.xcodeproj\xcshareddata\xcschemes\LingoKey.xcscheme (3951 bytes)
Targets: LingoKey (34 sources, 3 resources), LingoKeyKeyboard (30 sources, 3 resources), LingoKeyTests (17 sources)
Validated 792 checks on LingoKey.xcodeproj\project.pbxproj and related files.
Objects: 206 (reachable: 206)
Sources: app=34 keyboard=30 tests=17; resources: app=3 keyboard=3; embed=1
All structural checks passed.
```

The validator actually parses `project.pbxproj` (OpenStep plist) and verifies: every 24-hex reference resolves; all 206 objects reachable from root; every group path resolves to a real file on disk (including asset catalog and icon PNG); target source/resource phases match an independent directory scan; duplicate membership absent; keyboard extension embedded via `PBXCopyFilesBuildPhase` (`dstSubfolderSpec=13`, `RemoveHeadersOnCopy`) with target dependency; test target hosted by app via `TEST_HOST`/`BUNDLE_LOADER` and depends on app; bundle IDs; deployment target 18.0; Swift 5.0; Debug testability; keyboard `APPLICATION_EXTENSION_API_ONLY=YES`, `SKIP_INSTALL=YES`, runpaths; `SystemTranslationEngine`/`Coordinator` excluded from keyboard; Info.plist extension keys and `RequestsOpenAccess`/`IsASCIICapable`; entitlements App Group consistency with `AppStorageLocation`; privacy manifests declarations; shared scheme XML targets/actions; asset catalog JSON and 1024×1024 8-bit RGB PNG header. Plists are parsed with Python `plistlib`; JSON with `json`.

### Docs / workflow checks (temporary helper)

A helper (not shipped in `Scripts/`) checked Markdown relative links, YAML structure of `.github/workflows/ios.yml`, `bash -n` syntax (WSL Ubuntu bash, LF line endings) of every workflow `run:` block, balanced `${{ }}` expressions, required docs existence, and the embedded simulator-selector Python on a sample `simctl` JSON payload:

```
Validated 96 doc/workflow checks.
All doc/workflow checks passed.
```

The workflow itself has also run successfully on GitHub (three jobs green; see [GITHUB_ACTIONS.md](GITHUB_ACTIONS.md)).

### App icon

`python Scripts/generate_app_icon.py` generated `LingoKey/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (49,660 bytes, 1024×1024 RGB PNG, no alpha) and was visually inspected. `validate_project.py` checks the PNG header and `Contents.json` reference.

## 4. Manual verification checklist for the first Mac/device session

Run these once Xcode builds the project; record actual device/iOS version and results. Do not mark them passed until observed.

**App**
- [ ] Onboarding shows; Get started persists and enters tabs.
- [ ] Home: explicit Translate with English → Arabic phrasebook phrase (`Hello` → Arabic); result card shows "Offline Phrasebook", limited/experimental badges, engine time; copy/favorite work.
- [ ] Home: free-form sentence with Google (network) or Apple Translation on a physical iOS 18+ device (supported pair) triggers translation; if the first engine fails, Lingva is tried and the result names the engine that answered with a fallback notice; needs-download pair shows system download flow; unsupported pair/Simulator shows explicit error (no fake result).
- [ ] Auto-detect English and Arabic; approximate notice when low confidence; Arabic auto-detection covers Modern Standard Arabic only.
- [ ] Non-natural tone with forced phrasebook/Apple shows explicit "style unsupported" error.
- [ ] Preferred engine forced to unavailable/wrong-pair engine or failing engine shows explicit error, no silent fallback.
- [ ] Languages screen lists 13 catalog entries plus the auto-detect control, RTL/LTR and EXPERIMENTAL labels; source==target handling.
- [ ] Models & Packs: live routes/availability; phrasebook size 7,452 bytes; no fake download UI.
- [ ] History off by default; turning on then translating adds entry; Clear history works; favorites add/remove/dedupe; Delete all data clears history + favorites and in-memory cache.
- [ ] Privacy & Help screens render; deletion confirmations work.
- [ ] Memory warning clears cache (simulate in Simulator); light/dark mode.

**Keyboard extension (device; Simulator optional)**
- [ ] App installed; LingoKey appears in Settings → Keyboards; adding it shows Full Access toggle.
- [ ] Typing works with Full Access OFF: English letters, shift one-shot/caps double-tap, `123`, `#+=`, ABC, Arabic layout/diacritics/`١٢٣`/`#+=` and last row `ء ظ ط ذ د ز ر و ى`, space, return, backspace + press-and-hold repeat, globe switching.
- [ ] Globe omitted when `needsInputModeSwitchKey == false`; long-press globe picker works with touch event; fallback advances without event.
- [ ] Language toolbar: source pill shows current source/auto flag + code, target pill shows target flag + code; swap disabled and dimmed while source is auto-detect. Tapping either pill opens the keyboard-height `تغيير اللغة` overlay (no `UIMenu`).
- [ ] Language picker visual/touch: bold centered title, circular ✓ top-left, circular swap centered between two wheel columns; target column left (default `العربية` centered), source column right (default `الإنجليزية` centered); source has extra `الكشف التلقائي` row with globe icon; flags sit toward the center gap; fixed center highlight pill; rows fade to near-invisible at top/bottom edges; selected row bold white.
- [ ] Language picker behavior: dragging snaps to the nearest row; tapping a row scrolls it to center and selects it; selecting a language already on the other side moves that other side to the previous opposite language (or fallback when source was auto); swap exchanges both sides (disabled for auto); ✓ commits and persists the pair across keyboard close/reopen; overlay closes on keyboard disappearance; clipboard checks are paused while open.
- [ ] Typed phrasebook translation (works without Full Access): type `Hello` before cursor → Translate → spinner → text before cursor is automatically replaced by the Arabic translation (no extra result panel); unknown phrase shows explicit error panel with badge; typing dismisses/cancels; stale result never appears after rapid actions.
- [ ] Typed Google/Lingva translation with Full Access: free-form sentence translates via Google; if Google is rate-limited/fails (e.g. HTTP 429), Lingva is tried and the result shows the fallback engine; if all engines fail, explicit error is shown. Without Full Access only the phrasebook works (no network).
- [ ] Auto-detect source: select `الكشف التلقائي` from picker; swap disabled; typed English/Arabic source is detected and translated to target; undetectable text shows explicit `.languageNotDetected` error.
- [ ] Clipboard bubble: default no automatic pasteboard read without Full Access. With Full Access, each new pasteboard change is auto-translated once at activation (or when `changeCount` changes while visible) and shown in a display-only bubble with close button and spinner while loading; reopening the keyboard with the same clipboard does **not** auto-translate it again; tapping the translation key shows the cached bubble or translates the current clipboard on demand. Long translated text wraps fully with no `…` truncation and scrolls inside the bubble if it exceeds the space above the key; nothing is inserted or copied automatically. Copied text in the target language is translated back into the source language (bidirectional); auto-detect source translates into the target; ignored URL/short/long/same-content text shows no bubble.
- [ ] Opening the language picker cancels an active translation/clipboard check, hides the clipboard bubble, resets pending auto-replace, and hides alternates; it does not trigger clipboard reads while visible.
- [ ] Keyboard history: saved after a successful automatic typed replace when History is on + Full Access (Insert/Copy controller paths, if ever exposed, follow the same rule); off or no Full Access → no file write; history appears in app Library next refresh.
- [ ] Light/dark keyboard theme including picker background/highlight/controls, portrait/landscape height, banner/panel height adjustments, home-indicator devices, iPad if supporting.
- [ ] Haptics on/off setting behavior (picker opening/selection/confirm respects haptics setting).
- [ ] No crash/memory warning killing the extension during phrasebook first load on device.

**Provisioning**
- [ ] Both targets sign with your team; App Group `group.com.lingokey.app` active for both; `AppStorageLocation.isUsingSharedContainer()` is true on device (container exists); keyboard reads app settings after changing them in app.
- [ ] Free Apple ID path (Windows + Sideloadly): keep **Remove Extensions OFF** so `LingoKeyKeyboard.appex` stays embedded; enable Full Access on device. With no App Group entitlement, expect separate local defaults/storage between app and keyboard (pair persistence across keyboard restarts still works; app↔keyboard sharing and keyboard→app history do not).

## 5. Continuous integration

GitHub Actions is configured in `.github/workflows/ios.yml` and has run successfully on the public repository. It runs three jobs on the `xcode-27` runner: core tests + benchmark, iOS Simulator build + hosted tests, and an unsigned device archive packaged as an IPA artifact. The most recent verified run [50531070853](https://github.com/jepthoniq/LingoKey/actions/runs/50531070853) (commit `5e1d025`) passed all three jobs with 112 hosted test cases (87 core + 25 iOS) in 14 suites, including the full-text bubble, once-only/on-demand clipboard, wheel picker layout tests, day/night appearance, and the ة key beside ك; physical-device verification is still required. See [GITHUB_ACTIONS.md](GITHUB_ACTIONS.md) for run IDs, artifacts, and re-signing notes.
