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
| [50313500494](https://github.com/jepthoniq/LingoKey/actions/runs/50313500494) | `0e6e154` | 3/3 jobs green; standard-order Arabic rows, compact toolbar, Google 429 retry |
| [50309327166](https://github.com/jepthoniq/LingoKey/actions/runs/50309327166) | `3ec9e91` | 3/3 jobs green; Google engine, automatic clipboard bubble, direct replace; 99 hosted test cases passed |
| [50288025474](https://github.com/jepthoniq/LingoKey/actions/runs/50288025474) | `e5924c8` | 3/3 jobs green after the Arabic UI localization |
| [50281194163](https://github.com/jepthoniq/LingoKey/actions/runs/50281194163) | `8f7af9e` | 3/3 jobs green (core tests, Simulator build + hosted tests, unsigned IPA) |
| [50279824987](https://github.com/jepthoniq/LingoKey/actions/runs/50279824987) | `5318071` | 3/3 jobs green; 94 hosted test cases passed (77 core + 17 iOS), `** TEST SUCCEEDED **`; archive succeeded |

Earlier runs: `50278020543` (cancelled while queued on `macos-15`), `50279560526` (first real Xcode
compile error in `KeyboardViewController.swift`, fixed in `5318071`), and `50285822329` (one iOS test
asserted the old English Simulator message after the UI was localized; fixed in `e5924c8`). They are
kept in the Actions history.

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

## Enabling the keyboard on iPhone

1. Install the app (signed build).
2. Open **Settings → General → Keyboard → Keyboards → Add New Keyboard…**.
3. Choose **LingoKey**.
4. Tap **LingoKey** in the Keyboards list and turn on **Allow Full Access** only if you want clipboard
   suggestions or keyboard-to-app shared history. Typing and phrasebook translation work without it.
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
