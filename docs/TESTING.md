# Testing & Verification

This file separates **what was actually executed** (with dates, environment, and raw results) from **what still must be run on a Mac/device**.

## 1. Verified vs. unverified at a glance

| Layer | How verified | Result | Date |
| --- | --- | --- | --- |
| SwiftPM core package + core tests (`Shared/Core`, `LingoKeyTests/Core`) | `swift test` on Linux x86_64 (WSL2 Ubuntu 26.04, Swift 6.4.2) | **77 tests, 0 failures, 0.788 s** | 2026-12-18 |
| Keyboard translation state machine (non-UIKit) | Scratch SwiftPM target compiling `Shared/Core` + `KeyboardTranslationController.swift` | **Build complete (9.93 s)**; no unit tests run against it directly | 2026-12-18 |
| Syntax of all Swift files (project + benchmark) | `swiftc -frontend -parse -swift-version 5` per file | **50/50 parsed, 0 failures** (syntax only) | 2026-12-18 |
| Core benchmark | `swift build -c release --product LingoKeyBench` + run binary | **Build complete (24.46 s)**; results in [PERFORMANCE.md](PERFORMANCE.md) | 2026-12-18 |
| Xcode project structure | `python Scripts/validate_project.py` | **694 checks passed** across 176 reachable objects | 2026-12-18 |
| Workflow YAML + shell syntax + docs links | Temp Python/PyYAML helper + WSL `bash -n` | **74 checks passed** | 2026-12-18 |
| App target, keyboard extension target, iOS-only code, iOS tests (17 XCTest methods), SwiftUI/UIKit rendering, Apple Translation, NaturalLanguage | **Never built or run** — no Xcode/macOS/Simulator/device available | **NOT VERIFIED** | — |
| GitHub Actions workflow on GitHub | Never pushed/run | **NOT VERIFIED** | — |

> Static checks and Linux core tests do **not** prove that the Xcode project compiles. Treat the first `xcodebuild` run as the real iOS compile milestone.

## 2. Test inventory

### Core tests (`LingoKeyTests/Core/`, 77 XCTest methods, passed on Linux)

| File | Coverage areas |
| --- | --- |
| `TestSupport.swift` | Shared fixtures/helpers (temporary directories, sample requests, fake engines, etc.) |
| `PhrasebookEngineTests.swift` | Dataset decode/validation, bundled resource loading + real byte size, exact hits both directions, misses → `.phraseNotFound`, limited/experimental notices, style rejection, lazy loading behavior |
| `EngineRegistryTests.swift` | Live capability/availability reporting per pair, unsupported pairs, scoring, route ordering, `selectRoute`, preferred-engine handling, download-needed route usability |
| `TranslationManagerTests.swift` | Explicit and auto-detected source language, approximate detection notice, same-language rejection, routing/errors (preferred unavailable, style unsupported, engine unavailable), cancellation, stale-result protection, debounce option, timeout, in-memory cache behavior/clear, `ar-IQ` quality upgrade to experimental |
| `TranslationLibraryTests.swift` | History opt-in (nil when disabled), limit 200, ordering, favorites add/dedupe/remove/clear, history remove/clear, delete all, persistence reload/atomic write/flush |
| `ModelManagerTests.swift` | Bundled pack always installed, unknown pack errors, no download source with `downloader == nil`, mock download progress/install/state manifest persistence, cancel, retry, failure, remove, storage accounting |
| `TextUtilitiesTests.swift` | Direction + Arabic script ranges, normalization (harakat/tatweel/case/punctuation/whitespace), source extraction/limit, clipboard policy decisions (empty/too short/long/URL/duplicate/same target/pair unsupported), fingerprint, shift state machine (one-shot/double-tap caps), keyboard layouts for English/Arabic pages, shifted variants, RTL row ordering, globe key presence, mode-key labels |

Run command (from `LingoKey/`):

```bash
swift test
```

Actual output tail from the final fresh-copy rerun (2026-12-18 13:33:13 UTC on the VM):

```
Test Suite 'Debug-linux-x86_64.xctest' passed at 2026-12-18 13:33:13.489
	 Executed 77 tests, with 0 failures (0 unexpected) in 0.788 (0.788) seconds
Test Suite 'All tests' passed at 2026-12-18 13:33:13.489
	 Executed 77 tests, with 0 failures (0 unexpected) in 0.788 (0.788) seconds
```

Environment: `/opt/swift-6.4.2/usr/bin/swift`, WSL2 Ubuntu 26.04, x86_64; copied to an ASCII temp path (`/mnt/c/Users/x2/AppData/Local/Temp/lk_validate/LingoKey`) before running.

Earlier run timings: the same 77 tests ran in 0.665 s before the benchmark target was added and 0.857 s on an earlier fresh copy; counts stayed 77/0. Timings vary by run and are not a performance claim.

### iOS-only tests (`LingoKeyTests/iOS/`, 17 XCTest methods, **never run**)

| File | Methods | Intended coverage |
| --- | --- | --- |
| `SharedPreferencesTests.swift` | 6 | Fresh suite defaults, round-trip persistence across instances, unrelated keys untouched, clearing preferred engine removes key, reset defaults, only known `lingokey.settings.*` keys written with short values (no text content) |
| `AppStorageLocationTests.swift` | 4 | App Group identifier constant matches entitlements, file paths inside `LingoKeyData`, shared container reporting consistency, `TranslationLibrary` round-trip in host app storage |
| `SystemTranslationEngineTests.swift` | 4 | Engine metadata/capabilities (no `ar-IQ`, natural-only, not keyboard-usable), direct `translate` refuses with `.systemSessionRequired`, `en→ar-IQ` unavailable, Simulator reports explicit unavailability / device base availability ready |
| `NaturalLanguageDetectorTests.swift` | 3 | Empty/whitespace → nil, English detection, Arabic script maps to `ar` and never `ar-IQ` |

Expected total when the hosted test target runs in Xcode: **94 methods** (77 core + 17 iOS). This is unverified because no Apple frameworks/Xcode exist here.

Command to run once on a Mac (after signing/team setup if needed):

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

Run over every Swift file under `LingoKey/`, `LingoKeyKeyboard/`, `LingoKeyTests/`, `Shared/`, and `Benchmarks/` (50 files):

```
PARSED=50 FAILED=0
```

What this proves: no syntax errors. What it does **not** prove: type correctness, availability of Apple-only APIs, protocol conformance, concurrency diagnostics, or linking. It was also run on all iOS-only Swift files.

### Scratch typecheck of keyboard translator + core

A temporary SwiftPM target (`KeyTypecheck`, not part of the delivered repo) compiled all 12 `Shared/Core/**/*.swift` files together with `LingoKeyKeyboard/KeyboardTranslationController.swift` using Swift 6.4.2:

```
Build complete! (9.93 secs)
```

`AppStorageLocation.swift` and `SharedPreferences.swift` were removed from that scratch target because `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)` is Apple-platform-only and cannot typecheck on Linux. No UIKit/SwiftUI/NaturalLanguage/Translation files were typechecked.

### Xcode project structural validator

```bash
python Scripts/generate_xcodeproj.py
python Scripts/validate_project.py
```

Actual output (repeated after adding Privacy manifests, benchmark, docs, and workflow):

```
Wrote LingoKey.xcodeproj\project.pbxproj (52433 bytes)
Wrote LingoKey.xcodeproj\xcshareddata\xcschemes\LingoKey.xcscheme (3951 bytes)
Targets: LingoKey (30 sources, 3 resources), LingoKeyKeyboard (23 sources, 2 resources), LingoKeyTests (11 sources)
Validated 694 checks on LingoKey.xcodeproj\project.pbxproj and related files.
Objects: 176 (reachable: 176)
Sources: app=30 keyboard=23 tests=11; resources: app=3 keyboard=2; embed=1
All structural checks passed.
```

The validator actually parses `project.pbxproj` (OpenStep plist) and verifies: every 24-hex reference resolves; all 176 objects reachable from root; every group path resolves to a real file on disk (including asset catalog and icon PNG); target source/resource phases match an independent directory scan; duplicate membership absent; keyboard extension embedded via `PBXCopyFilesBuildPhase` (`dstSubfolderSpec=13`, `RemoveHeadersOnCopy`) with target dependency; test target hosted by app via `TEST_HOST`/`BUNDLE_LOADER` and depends on app; bundle IDs; deployment target 18.0; Swift 5.0; Debug testability; keyboard `APPLICATION_EXTENSION_API_ONLY=YES`, `SKIP_INSTALL=YES`, runpaths; `SystemTranslationEngine`/`Coordinator` excluded from keyboard; Info.plist extension keys and `RequestsOpenAccess`/`IsASCIICapable`; entitlements App Group consistency with `AppStorageLocation`; privacy manifests declarations; shared scheme XML targets/actions; asset catalog JSON and 1024×1024 8-bit RGB PNG header. Plists are parsed with Python `plistlib`; JSON with `json`.

### Docs / workflow checks (temporary helper)

A helper (not shipped in `Scripts/`) checked Markdown relative links, YAML structure of `.github/workflows/ios.yml`, `bash -n` syntax (WSL Ubuntu bash, LF line endings) of every workflow `run:` block, balanced `${{ }}` expressions, required docs existence, and the embedded simulator-selector Python on a sample `simctl` JSON payload:

```
Validated 74 doc/workflow checks.
All doc/workflow checks passed.
```

The workflow has **not** run on GitHub; YAML syntax validation is not a CI run.

### App icon

`python Scripts/generate_app_icon.py` generated `LingoKey/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (49,660 bytes, 1024×1024 RGB PNG, no alpha) and was visually inspected. `validate_project.py` checks the PNG header and `Contents.json` reference.

## 4. Manual verification checklist for the first Mac/device session

Run these once Xcode builds the project; record actual device/iOS version and results. Do not mark them passed until observed.

**App**
- [ ] Onboarding shows; Get started persists and enters tabs.
- [ ] Home: explicit Translate with English → Arabic phrasebook phrase (`Hello` → Arabic); result card shows "Offline Phrasebook", limited/experimental badges, engine time; copy/favorite work.
- [ ] Home: free-form sentence with Apple Translation on a physical iOS 18+ device (supported pair) triggers system translation; needs-download pair shows system download flow; unsupported pair/Simulator shows explicit error (no fake result).
- [ ] Auto-detect English and Arabic; approximate notice when low confidence; `ar-IQ` never auto-detected.
- [ ] Non-natural tone with forced phrasebook/Apple shows explicit "style unsupported" error.
- [ ] Preferred engine forced to unavailable/wrong-pair engine shows explicit error, no silent fallback.
- [ ] Languages screen lists 14 entries, RTL/LTR and EXPERIMENTAL labels; source==target handling.
- [ ] Models & Packs: live routes/availability; phrasebook size 9,462 bytes; no fake download UI.
- [ ] History off by default; turning on then translating adds entry; Clear history works; favorites add/remove/dedupe; Delete all data clears history + favorites and in-memory cache.
- [ ] Privacy & Help screens render; deletion confirmations work.
- [ ] Memory warning clears cache (simulate in Simulator); light/dark mode.

**Keyboard extension (device; Simulator optional)**
- [ ] App installed; LingoKey appears in Settings → Keyboards; adding it shows Full Access toggle.
- [ ] Typing works with Full Access OFF: English letters, shift one-shot/caps double-tap, `123`, `#+=`, ABC, Arabic layout/diacritics/`١٢٣`/`#+=`, space, return, backspace + press-and-hold repeat, globe switching.
- [ ] Globe omitted when `needsInputModeSwitchKey == false`; long-press globe picker works with touch event; fallback advances without event.
- [ ] Typed phrasebook translation: type `Hello` before cursor → Translate → result panel (loading → result); Insert inserts; typing dismisses/cancels; stale result never appears after rapid actions.
- [ ] Replace only for typed source ≤120 chars; changing text before cursor before tapping Replace cancels with explicit error and changes nothing; Replace does not save history.
- [ ] Typed source >120 chars: Replace not offered; Insert/Copy still work.
- [ ] Clipboard toolbar without Full Access → explicit FULL ACCESS NEEDED message, no pasteboard read. With Full Access → reads clipboard once, phrasebook translation, Insert/Copy; Copy without Full Access (possible if permission revoked) shows explicit message.
- [ ] Clipboard suggestion: default off → no banner. Enable in app + Full Access → new eligible clipboard text shows compact banner once; typing/dismiss hides; tapping translates; same content not re-suggested in same keyboard session; URL/too-long/same-target text ignored.
- [ ] Keyboard history: only saved on Insert/Copy with History on + Full Access; off → no file write; Replace doesn't write; history appears in app Library after flush/next refresh.
- [ ] Light/dark keyboard theme, portrait/landscape height, banner/panel height adjustments, home-indicator devices, iPad if supporting.
- [ ] Haptics on/off setting behavior.
- [ ] No crash/memory warning killing the extension during phrasebook first load on device.

**Provisioning**
- [ ] Both targets sign with your team; App Group `group.com.lingokey.app` active for both; `AppStorageLocation.isUsingSharedContainer()` is true on device (container exists); keyboard reads app settings after changing them in app.

## 5. Continuous integration

See [GITHUB_ACTIONS.md](GITHUB_ACTIONS.md) for the included `.github/workflows/ios.yml` template (Linux-style core tests on macOS, simulator build + hosted tests) and its unverified status. The first GitHub Actions run will be the first real Xcode compile of the iOS code.
