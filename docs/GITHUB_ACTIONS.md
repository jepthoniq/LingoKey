# GitHub & GitHub Actions

## Status

- The project has **not** been uploaded to GitHub from the authoring environment. The workspace was not a git repository, and no GitHub credentials/remote were available or used.
- A workflow template is included at `.github/workflows/ios.yml` (inside the `LingoKey/` repo root). **It has not been run on GitHub yet** — the first Actions run on your repository is its first real test. Expect normal CI setup iterations (runner label, Xcode version, simulator selection, signing).

## 1. Push LingoKey to GitHub

The repository root must be the `LingoKey/` folder itself so that `LingoKey.xcodeproj`, `Package.swift`, `Shared/`, and `.github/workflows/ios.yml` sit at the repo root.

From a machine with Git (for example Git for Windows in the parent folder, or a Mac):

```bash
cd LingoKey
git init -b main
git add .
git commit -m "Initial LingoKey project"
# Option A: GitHub CLI (installed + `gh auth login` done)
gh repo create LingoKey --private --source=. --remote=origin --push
# Option B: create an empty repo in the GitHub web UI, then:
git remote add origin https://github.com/<your-account>/LingoKey.git
git push -u origin main
```

Do not commit signing certificates, provisioning profiles, API keys, or your Apple team secrets. The workflow template needs **no secrets** for simulator builds/tests.

## 2. What `.github/workflows/ios.yml` does

Triggers: pushes to `main`, pull requests, and manual `workflow_dispatch`.

| Job | Runner | What it runs | Secrets needed |
| --- | --- | --- | --- |
| `core` | `macos-15` | `swift --version`, `swift test`, `swift build -c release --product LingoKeyBench` | None |
| `ios` | `macos-15` | `xcodebuild build` for `generic/platform=iOS Simulator` with `CODE_SIGNING_ALLOWED=NO`; selects the newest available iPhone Simulator via `xcrun simctl ... --json` + Python; runs `xcodebuild test` for the shared `LingoKey` scheme and uploads the `.xcresult` artifact | None |

Notes and likely adjustments:

- **Runner label:** `macos-15` is used because Xcode 16 on macOS 15 ships the iOS 18 SDK required by the project's `IPHONEOS_DEPLOYMENT_TARGET = 18.0`. If GitHub retires or renames that label for your account, change `runs-on:` to an available macOS image label (for example `macos-26` or `macos-latest`) and confirm the job's `xcodebuild -version` prints Xcode 16 or later. GitHub's runner images determine the default Xcode; if you need a specific one, add a step to select it (or use a Xcode-selection action).
- **No Xcode project signing required for Simulator:** the `ios` job sets `CODE_SIGNING_ALLOWED=NO`. The app's `DEVELOPMENT_TEAM` is empty in the generated project; Simulator builds don't need a team. If `xcodebuild test` complains about signing for the hosted test app on your runner image, remove `CODE_SIGNING_ALLOWED=NO` from the test step (Simulator usually ad-hoc signs without a team) or set `CODE_SIGN_STYLE=Manual`/`CODE_SIGN_IDENTITY=""`.
- **Core job on macOS:** `Package.swift` compiles only `Shared/Core` and `LingoKeyTests/Core` plus the benchmark; it never compiles UIKit/SwiftUI/iOS files.
- **The iOS job has never run.** The iOS-only sources have only been syntax-parsed on Linux. The first GitHub Actions run will be the first Xcode compile of the app, keyboard extension, and iOS tests. Fix compile errors in the repository and re-run.
- **Simulator expectations:** `SystemTranslationEngineTests.testSimulatorReportsExplicitUnavailability` expects `.unavailable` on Simulator, which matches the implemented behavior. `NaturalLanguageDetector` tests need the Simulator runtime's NaturalLanguage support (normally present). The phrasebook resources are copied into both the app and extension bundles and into the hosted test bundle's host app.
- **Artifact:** the test job uploads `LingoKeyTests.xcresult` to the workflow run's Artifacts section (available even on failure if produced). Download it and open in Xcode's result browser to inspect failures.

## 3. Building an installable app for a physical iPhone via Actions

The included workflow builds **for Simulator**, not a signed device `.ipa`. Installing on a device requires Apple code signing:

1. A paid **Apple Developer Program** team (the App Groups capability on both `com.lingokey.app` and `com.lingokey.app.keyboard` is required by the entitlements; free personal teams generally cannot provision App Groups).
2. Register/confirm the App IDs and App Group `group.com.lingokey.app` in your developer account, and create development (or distribution) provisioning profiles for both bundle IDs.
3. Store in GitHub Actions secrets (never commit):
   - Apple Distribution / Development certificate `.p12` (base64) and its password
   - provisioning profile(s) (base64)
   - your Team ID
4. Add a macOS job that:
   - decodes the `.p12` and imports it into a temporary keychain (`security create-keychain`, `security import`, `security set-key-partition-list`);
   - decodes profiles into `~/Library/MobileDevice/Provisioning Profiles/`;
   - runs `xcodebuild archive -project LingoKey.xcodeproj -scheme LingoKey -configuration Release -destination 'generic/platform=iOS' -archivePath build/LingoKey.xcarchive DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Manual ...`;
   - exports with an `ExportOptions.plist` (`xcodebuild -exportArchive -archivePath build/LingoKey.xcarchive -exportPath build/export -exportOptionsPlist ExportOptions.plist`) producing an `.ipa` artifact;
   - optionally uploads to TestFlight with an App Store Connect API key (fastlane or `xcrun altool`/`notarytool` as applicable).
5. Check your Apple agreements for whether automated cloud signing/notarization is permitted for your account.

This signing workflow is intentionally **not** included as an active YAML file because it cannot be tested without your certificates/team and account-specific identifiers. If you prefer, you can also download the simulator/CI-built source on a Mac and use Xcode's automatic signing with your team locally, or run the archive on a self-hosted Mac runner.

## 4. Before your first CI run

- [ ] Push `LingoKey/` as the repo root (check `.github/workflows/ios.yml` appears in GitHub's Actions tab).
- [ ] Ensure GitHub Actions is enabled for the repository.
- [ ] Open the workflow run; check `xcodebuild -version` and fix any first-compile errors reported.
- [ ] Optionally add a branch protection rule requiring `core` and `ios` to pass.
