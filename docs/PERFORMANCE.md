# Performance Report

## What was actually measured — and what was not

**Measured (2026-12-18):** release-build microbenchmarks of the platform-independent core (`LingoKeyBench`) on a Linux x86_64 WSL2 VM, plus the wall time of the Linux core test run.

**Not measured (no device or Instruments session available):**
- No key-tap-to-character latency, keyboard extension launch/activation time, or app launch time on iOS.
- No UIKit/SwiftUI rendering or layout performance, no scroll performance.
- No Apple Translation latency or download time.
- No memory footprint, binary/asset size, energy/battery, or thermal numbers.
- No real iPhone/iPad hardware measurements of any kind.

The Xcode project does build and archive successfully in GitHub Actions (see [GITHUB_ACTIONS.md](GITHUB_ACTIONS.md)), but CI does not measure performance; build success is not a speed claim.

Everything below describes a Linux VM running Swift 6.4.2 on x86_64. It is useful for spotting algorithmic regressions in the core, **not** as a claim about iOS keyboard speed.

## Environment and command

| Item | Value |
| --- | --- |
| Date | 2026-12-18 |
| Host | Windows 11 + WSL2 Ubuntu 26.04, x86_64 |
| Swift | `/opt/swift-6.4.2/usr/bin/swift` — Swift 6.4.2 |
| Working copy | `C:\Users\x2\AppData\Local\Temp\lk_validate\LingoKey` (ASCII temp path; copy of `LingoKey/`) |
| Build | `swift build -c release --product LingoKeyBench` → Build complete (24.46 s) |
| Run | `.build/out/Products/Release-linux-x86_64/LingoKeyBench` |
| Dataset | `phrasebook.json`: 84 entries, 7,452 bytes |

Benchmark harness: 20% warm-up iterations, then 5 timed rounds; reports mean and best microseconds per operation (`us/op`). Each measured closure is `async` and awaited once per operation.

## Raw results (Release binary)

```
LingoKey core microbenchmarks
Phrasebook: 84 entries, 7452 bytes on disk
KeyboardLayoutProvider.layout en letters                           mean   78.316 us/op  best   73.398 us/op  (20000 ops x 5 rounds)
KeyboardLayoutProvider.layout en letters shifted                   mean   85.436 us/op  best   79.805 us/op  (20000 ops x 5 rounds)
KeyboardLayoutProvider.layout en numbers                           mean   75.154 us/op  best   71.287 us/op  (20000 ops x 5 rounds)
KeyboardLayoutProvider.layout ar letters (RTL rows)                mean   79.037 us/op  best   73.178 us/op  (20000 ops x 5 rounds)
KeyboardLayoutProvider.layout ar diacritics (RTL rows)             mean   74.299 us/op  best   72.715 us/op  (20000 ops x 5 rounds)
KeyboardLayoutProvider.layout ar numbers                           mean   71.661 us/op  best   69.514 us/op  (20000 ops x 5 rounds)
TextUtilities.normalizedForLookup (English word)                   mean  108.738 us/op  best  102.491 us/op  (50000 ops x 5 rounds)
TextUtilities.normalizedForLookup (Arabic with harakat)            mean  121.248 us/op  best   98.495 us/op  (50000 ops x 5 rounds)
LocalFingerprint.fingerprint (222 chars)                           mean   82.507 us/op  best   75.089 us/op  (20000 ops x 5 rounds)
ClipboardSuggestionPolicy.evaluate (suggest path)                  mean   97.396 us/op  best   96.347 us/op  (20000 ops x 5 rounds)
KeyboardTextExtractor.extractSource (500-char context)             mean  167.359 us/op  best  156.373 us/op  (20000 ops x 5 rounds)
OfflinePhrasebookEngine.translate en->ar exact hit                 mean  108.088 us/op  best  104.028 us/op  (20000 ops x 5 rounds)
OfflinePhrasebookEngine.translate ar->en exact hit                 mean  109.178 us/op  best  108.573 us/op  (20000 ops x 5 rounds)
OfflinePhrasebookEngine.translate miss (phraseNotFound)            mean  131.161 us/op  best  129.494 us/op  (20000 ops x 5 rounds)
HeuristicLanguageDetector.detect (English question)                mean   83.376 us/op  best   82.607 us/op  (10000 ops x 5 rounds)
TranslationManager.translate en->ar (cache-miss cycle, 84 phrases) mean  535.565 us/op  best  486.547 us/op  (2000 ops x 5 rounds)
```

### Honest interpretation

- These are **not** pure algorithmic costs. Every operation awaits an `async` closure inside the harness; an earlier run of the Debug binary produced numbers in a similar range (~70–170 µs), so a large share of the per-op time is Swift concurrency/task scheduling and VM overhead, not the layout/lookup work itself. Do not quote them as expected key-tap latency.
- Relative pattern is still informative for core regressions: cache-miss `TranslationManager.translate` (detection + routing + scoring + phrasebook lookup + timeout task group) costs several times a direct phrasebook translate; phrasebook hits vs misses are close; layout construction is cheap enough that it must only happen on page/language/shift changes, never inside character insertion (the controller meets this: `reloadKeyboardLayout()` is not called for ordinary English character taps except shift consumption).
- The phrasebook translation path is served lazily; the first call loads/validates JSON and builds the index. The benchmark warms up before timing, so first-load cost is **not** included.
- The `TranslationManager.translate` benchmark cycles through all 84 unique phrases with 2,000 ops × 5 rounds, so the 16-item cache is constantly churned (mostly cache-miss path). Each operation includes creating the timeout task group and routing/availability async calls.

## Core unit-test timing (not a performance claim)

- `swift test`: **87 tests, 0 failures in 1.253 s** (Linux x86_64, debug build, fresh copy after adding the Lingva engine, auto-detect source, and keyboard language picker) on 2026-12-19.
- Release benchmark build and benchmark numbers above: last measured 2026-12-18 on a fresh copy; **not rerun** for the Lingva/auto-detect/picker changes.
- Earlier runs varied (0.665 s before the benchmark target was added; 0.742 s and 0.857 s and 0.788 s on fresh copies with 84 tests); timings are not stable metrics.

## Threading design intent relevant to future iOS measurement

- Key taps: main-thread synchronous work only; no JSON, file I/O, network, or inference. Layout regeneration occurs on page/language/shift changes.
- Phrasebook JSON load/index: lazy behind `NSLock` guard, triggered from async engine calls handled by the `TranslationManager` actor (off the main thread).
- History/library writes: serialized on a private utility queue (`TranslationLibrary`) and a separate utility queue in the keyboard's `KeyboardHistoryWriter`.
- Clipboard language detection at activation (and when the visible pasteboard `changeCount` changes) runs asynchronously after reading the clipboard at most once per change; results are handled on MainActor after awaits; the `changeCount` timer only compares an integer. A persisted handled `changeCount` skips the automatic async path on keyboard reopen, and an explicit translation-key tap runs the same async detection on demand.
- Backspace repeat uses `Timer` on the main run loop in `.common` mode (0.45 s delay, 0.09 s interval), weak captures; timers invalidated on touch-up/teardown.

## How to measure for real (on a Mac / device)

The project already builds in CI. To measure performance:

1. **Core on macOS:** `swift build -c release --product LingoKeyBench && .build/release/LingoKeyBench` (path may vary by toolchain).
2. **Instruments:** Time Profiler on the keyboard extension while typing; Allocations/Leaks for extension memory; measure keyboard activation time and key-tap latency; OS Signpost intervals around `translationController` requests in `KeyboardTranslationController`.
3. **XCTest performance APIs:** add `measure { }` blocks for critical core functions (these run in the hosted iOS test target).
4. **Real-device translation:** measure phrasebook request-to-panel latency and Apple Translation session latency (including first-time language download separately) with signposts; record device model, iOS version, locale, and thermal state.
5. Replace this file's "not measured" sections with actual results only after running them.

`swift test` counts and benchmark outputs can be regenerated with the commands in [TESTING.md](TESTING.md).
