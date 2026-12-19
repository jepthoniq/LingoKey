# GitHub & GitHub Actions

## Repository

- Public repository: **https://github.com/jepthoniq/LingoKey**
- Default branch: `main`
- Workflow: `.github/workflows/ios.yml`

## Workflow jobs

Triggered by pushes to `main`, pull requests, and manual `workflow_dispatch`. All jobs run on the
`xcode-27` runner label (Xcode 27.1, iOS 27.1 Simulator runtime). **No secrets are needed.**

| Job | What it does | Artifact |
| --- | --- | --- |
| `core` | `swift --version`, `swift test`, `swift build -c release --product LingoKeyBench` | none |
| `ios` | Builds the app + keyboard for `generic/platform=iOS Simulator` with `CODE_SIGNING_ALLOWED=NO`, selects the newest available iPhone Simulator, runs the hosted `LingoKey` test scheme, uploads the result bundle | `LingoKeyTests-xcresult` |
| `unsigned-ipa` | Archives the app (with the embedded keyboard extension) for `generic/platform=iOS` without code signing, packages the IPA, uploads it | `LingoKey-unsigned-ipa` (zip containing `LingoKey-unsigned.ipa`) |

Notes:

- The `macos-15` label was tried first and queued with no runner assigned; `xcode-27` assigned runners
  immediately. Change `runs-on:` only if your account's available runner labels change.
- Simulator builds and tests do not require an Apple team or signing certificates.
- The unsigned IPA is **not installable as-is**. iOS requires it to be re-signed with a certificate and a
  provisioning profile before installation.

## Verified runs

| Run | Commit | Result |
| --- | --- | --- |
| [50531070853](https://github.com/jepthoniq/LingoKey/actions/runs/50531070853) | `5e1d025` | 3/3 jobs green; translation bubble uses the full keyboard width (no 320 pt cap) with a robust natural-width measurement, plus 4 bubble layout tests; 112 hosted test cases passed (87 core + 25 iOS) in 14 suites, `** TEST SUCCEEDED **`; `LingoKey-unsigned-ipa` artifact uploaded |
| [50523550208](https://github.com/jepthoniq/LingoKey/actions/runs/50523550208) | `6f39be3` | 3/3 jobs green; all Swift/Python source comments removed, translation bubble without the language/engine footer and auto-sized to the text, wheel picker layout + day/night appearance + ة beside ك verified; 108 hosted test cases passed (87 core + 21 iOS) in 13 suites, `** TEST SUCCEEDED **`; `LingoKey-unsigned-ipa` artifact uploaded |
| [50521611313](https://github.com/jepthoniq/LingoKey/actions/runs/50521611313) | `f4c55f0` | 3/3 jobs green; wheel picker rows with visible names and the selected row centered on the pill (4 layout tests), day/night appearance toggle, ة beside ك in the Arabic middle row, translation bubble without the language/engine footer and auto-sized to the text; 108 hosted test cases passed (87 core + 21 iOS) in 13 suites, `** TEST SUCCEEDED **`; `LingoKey-unsigned-ipa` artifact uploaded |
| [50502813061](https://github.com/jepthoniq/LingoKey/actions/runs/50502813061) | `5224b76` | 3/3 jobs green; full-text clipboard bubble (scrollable, no ellipsis) + automatic clipboard translation once per pasteboard change with persisted handled `changeCount` and on-demand translation key; 104 hosted test cases passed (87 core + 17 iOS); `LingoKey-unsigned-ipa` artifact uploaded (`LingoKey-unsigned.ipa` with embedded `LingoKeyKeyboard.appex`) |
| [50500662863](https://github.com/jepthoniq/LingoKey/actions/runs/50500662863) | `f25df82` | 3/3 jobs green; Lingva fallback, auto-detect source, keyboard-height wheel language picker; 104 hosted test cases passed (87 core + 17 iOS, confirmed in xcresult); artifact uploaded |
| [50363539682](https://github.com/jepthoniq/LingoKey/actions/runs/50363539682) | `63766d2` | 3/3 jobs green; Arabic last-row order + long-press alternates + two-column language picker base; 99 hosted test cases passed (82 core + 17 iOS); artifact uploaded |
| [50330890633](https://github.com/jepthoniq/LingoKey/actions/runs/50330890633) | `31b7312` | 3/3 jobs green; Google 429 retry + compact toolbar follow-up |
| [50313500494](https://github.com/jepthoniq/LingoKey/actions/runs/50313500494) | `0e6e154` | 3/3 jobs green; standard-order Arabic rows, compact toolbar, Google 429 retry |
| [50309327166](https://github.com/jepthoniq/LingoKey/actions/runs/50309327166) | `3ec9e91` | 3/3 jobs green; Google engine, automatic clipboard bubble, direct replace; 99 hosted test cases passed |
| [50288025474](https://github.com/jepthoniq/LingoKey/actions/runs/50288025474) | `e5924c8` | 3/3 jobs green after the Arabic UI localization |
| [50281194163](https://github.com/jepthoniq/LingoKey/actions/runs/50281194163) | `8f7af9e` | 3/3 jobs green (core tests, Simulator build + hosted tests, unsigned IPA) |
| [50279824987](https://github.com/jepthoniq/LingoKey/actions/runs/50279824987) | `5318071` | 3/3 jobs green; 94 hosted test cases passed (77 core + 17 iOS), `** TEST SUCCEEDED **`; archive succeeded |

Earlier runs: `50363159069` and `50361583328` (cancelled while queued/superseded by later pushes),
`50358660014` (completed with failure before the green run `50363539682`), `50278020543` (cancelled while queued on
`macos-15`), `50279560526` (first real Xcode compile error in `KeyboardViewController.swift`, fixed in
`5318071`), and `50285822329` (one iOS test asserted the old English Simulator message after the UI was
localized; fixed in `e5924c8`). Runs `50513920279`, `50516374407`, and `50518651074` failed only on
`KeyboardWheelLayoutTests.testSelectedWheelRowAlignsWithHighlightPill` while the wheel's scroll offset timing
was being fixed (UIScrollView clamped the programmatic offset before the stack's content size settled); fixed in
`f4c55f0`, whose run `50521611313` is fully green. They are kept in the Actions history.

## Downloading the unsigned IPA

1. Open https://github.com/jepthoniq/LingoKey/actions and select the latest green run.
2. Download `LingoKey-unsigned-ipa` from the run's **Artifacts** section (GitHub requires being signed in).
3. Unzip it. Inside is `LingoKey-unsigned.ipa` (`Payload/LingoKey.app` with the embedded
   `PlugIns/LingoKeyKeyboard.appex`).
4. Re-sign it with your own Apple certificate and a provisioning profile for both bundle IDs
   (`com.lingokey.app` and `com.lingokey.app.keyboard`) plus the App Group `group.com.lingokey.app`,
   then install it (for example with Apple Configurator, Xcode's Devices window, or another signing tool
   you trust). Free Apple IDs generally **cannot** provision App Groups.
5. Alternatively, build and sign directly in Xcode on a Mac (see [SETUP.md](SETUP.md)).

### Windows + free Apple ID (Sideloadly)

On a Windows PC without a Mac, Sideloadly can sign and install the unsigned IPA with a free Apple ID.
Keep **Remove Extensions OFF** in Sideloadly; otherwise the embedded `LingoKeyKeyboard.appex` is
stripped and the keyboard will not appear. After installing, add LingoKey under
**Settings → General → Keyboard → Keyboards** and enable **Allow Full Access** for network translation
(Google, with Lingva fallback) and the automatic clipboard translation bubble.

A free Apple ID cannot provision App Groups. In that setup the app and keyboard each fall back to their
own local `UserDefaults`/Application Support storage, so they do not share settings, history, or
favorites. The keyboard still persists its selected language pair and layout across close/reopen. After
re-signing a new IPA, delete the old app first if Sideloadly cannot upgrade it in place.

## Enabling the keyboard on iPhone

1. Install the app (signed build).
2. Open **Settings → General → Keyboard → Keyboards → Add New Keyboard…**.
3. Choose **LingoKey**.
4. Tap **LingoKey** in the Keyboards list and turn on **Allow Full Access** if you want network
   translation (Google → Lingva fallback), the automatic clipboard translation bubble, or
   keyboard-to-app shared history. Typing and exact phrasebook translation work without it.
5. In any app, tap a text field, then use the globe key (or long-press the globe) to switch to **LingoKey**.

## Signed device builds via Actions (optional)

The workflow intentionally does **not** contain signing secrets. To produce an installable signed IPA
in CI you would need:

1. A paid **Apple Developer Program** team (App Groups require a provisioning profile that supports
   them; free personal teams generally cannot).
2. Apple Distribution/Development certificate `.p12` (base64) and password, provisioning profiles for
   both bundle IDs (base64), and the Team ID stored as GitHub Actions secrets.
3. Additional workflow steps that import the certificate into a temporary keychain, install the
   profiles, run `xcodebuild archive` with `DEVELOPMENT_TEAM`/`CODE_SIGN_STYLE=Manual`, export the IPA
   with an `ExportOptions.plist`, and optionally upload to TestFlight.

Until that exists, the CI artifact is unsigned and device installation requires local re-signing.
