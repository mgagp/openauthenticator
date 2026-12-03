# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Open Authenticator: a cross-platform (Android, iOS, Windows, macOS, Linux) Flutter TOTP app with optional sync to a self-hostable backend (separate repo: `openauthenticator-app/backend`). This checkout is a fork of `Skyost/OpenAuthenticator`.

## Toolchain (machine-specific paths)

Toolchain locations are not hardcoded. They live in `dev-env.local` at the repo root (gitignored; copy `dev-env.example`), which sets `JAVA_HOME` (JDK 17 — the Android build targets Java 17; JDK 21 also works) and optionally `FLUTTER_ROOT`. Run Flutter/Gradle commands through the wrapper so the right JDK is used instead of whatever `java` is first on `PATH`:

```sh
scripts/with-env.sh flutter doctor -v        # Git Bash / POSIX
scripts\with-env.ps1 flutter build apk       # PowerShell
scripts/with-env.sh                          # no args: print resolved JAVA_HOME / java / flutter / dart
```

Flutter does not honor `JAVA_HOME` when Android Studio's bundled JBR is installed (its `flutter config --jdk-dir` setting wins), so the wrapper also syncs that user-global setting to `JAVA_HOME`. Do not search the filesystem for a JDK; read `dev-env.local`. If it is missing, ask the user for the paths.

### Windows desktop target (Linux stays disabled)

- **Current state** (issue #49, 2026-11-03, reverses #3 for Windows): the Windows desktop target is enabled and builds locally. Prerequisites on the dev machine: Windows Developer Mode on (plugin symlinks, see below) and **Visual Studio Build Tools 2022** with the "Desktop development with C++" workload (`winget install Microsoft.VisualStudio.2022.BuildTools --override "--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended --passive --wait"`). Nothing to add to `PATH`: Flutter finds Visual Studio through `vswhere`.
  ```sh
  scripts/with-env.sh flutter build windows --debug     # ~6 min cold -> build/windows/x64/runner/Debug/open_authenticator.exe
  scripts/with-env.sh flutter run -d windows
  ```
- **Why 2022 and not 2026**: VS 2026's STL rejects `<experimental/coroutine>`, which upstream's `local_auth_windows` still includes (error STL1011). CI runs on VS 2026 (`windows-latest`) and silences it with `-D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` (`.github/workflows/ci.yml`); locally, 2022 builds with no workaround.
- **Expected warnings**: `LNK4099` "PDB 'libcurl-d.pdb' was not found" from the prebuilt Firebase C++ SDK (debug symbols missing from upstream's dependency); harmless.
- **Plugin symlinks**: when a desktop target is enabled, `flutter pub get` and the build create `<platform>/flutter/ephemeral/.plugin_symlinks/`, symlinks the CMake build uses to reach native plugin code (`flutter_tools/lib/src/flutter_plugins.dart`, `createPluginSymlinks`). Windows only lets a non-admin create symlinks in Developer Mode; without it, `pub get` fails with "Building with plugins requires symlink support" (`ERROR_PRIVILEGE_NOT_HELD`). This is why #3 disabled the target.
- **Generated files**: like `macos/Flutter/GeneratedPluginRegistrant.swift`, `pub get` rewrites `windows/flutter/generated_plugin_registrant.{cc,h}` and `generated_plugins.cmake` with LF endings, which git reports as modified with no content diff. Discard them with `git restore`.
- **Linux** stays disabled (`flutter config --no-enable-linux-desktop`): it cannot be built on this Windows machine. CI builds it. The `flutter config` settings are per user account, so they affect every Flutter project on the machine.
- **EzKey on Windows**: the key store exists (CNG on the TPM, `packages/ezkey_keystore/windows/`, #134; keys are per Windows user, ADR-0004 D2), but EzKey stays hidden until a full trial run on the PC and the maintainer's decision (ADR-0004 D1; pasting the invitation, #158, and the desktop window handling around the device confirmation, D4, #163, are built). Contract test: `scripts/with-env.sh flutter test integration_test/ezkey/keystore_test.dart -d windows`; add `EZKEY_KEYSTORE_FORCE_SOFTWARE=1` (debug builds only) and `--dart-define=EZKEY_KEYSTORE_EXPECTED_TIER=none` to test the software fallback on a PC with a TPM.

## Setup and generated files

A fresh clone does not compile until the gitignored generated files exist (`lib/app.dart`, `**/*.g.dart`, `assets/images/**/*.si`):

```sh
flutter pub get
dart run open_authenticator:compile_svg                    # SVG assets -> .si (jovial_svg)
dart run build_runner build --delete-conflicting-outputs   # drift (database.g.dart) and other *.g.dart
dart run slang                                             # lib/i18n/**/*.json -> lib/i18n/translations.g.dart
dart run open_authenticator:generate                       # writes lib/app.dart (App.appName, backend URL, Sentry DSN, RevenueCat keys...)
flutter run
```

- **Pinned toolchain and dependencies** (issue #6, a fork-only divergence: upstream gitignores the lock). Goal: reproducible builds and non-flaky tests.
  - `pubspec.lock` is versioned. `flutter pub get` keeps it unchanged unless `pubspec.yaml` changes; use `flutter pub get --enforce-lockfile` to verify that.
  - `.flutter-version` holds the reference Flutter version (currently 3.50.1 / Dart 3.14.0, since the first upstream sync, #148). `scripts/with-env.*` warn when the active SDK differs. `pubspec.yaml` asks for Dart `^3.14.0`.
  - **No dependency initiative** (see "Upstream alignment"): never run `flutter pub upgrade` and never edit dependency ranges on our own. The lock changes only when an upstream sync changes `pubspec.yaml`: run `flutter pub get` and commit the updated lock in that sync PR. One exception, in a sync only: a git dependency upstream follows without a `ref` (`purchases_dart`) gets `flutter pub upgrade <that package>` when its locked commit no longer fits ([`docs/upstream-sync.md`](docs/upstream-sync.md)). Bump `.flutter-version` only when an upstream change requires a newer SDK.
  - Known and accepted: upstream still depends on the discontinued `forui_assets` (0.25) next to `forui` 0.28 (issue #4, closed as not planned).
- Run the steps through the wrapper (`scripts/with-env.sh <step>`). `build_runner` is the slow one (~1.5 min cold, about 620 outputs); the others take seconds.
- `pub get` rewrites `macos/Flutter/GeneratedPluginRegistrant.swift` with LF endings; with `core.autocrlf=true` git then reports it modified with no content diff (`git diff` is empty). Discard it with `git restore`; never commit it unless its content actually changed.
- `dart run open_authenticator:generate --help` lists the options; defaults point at the official backend with empty Sentry/RevenueCat keys. Never hand-edit `lib/app.dart`; regenerate it.
- Re-run `build_runner` after changing drift tables, and `slang` after editing translation JSON.

## Android device build (issue #10)

Debug build on a physical device, with no change to upstream files:

```sh
scripts/with-env.sh dart scripts/generate_google_services.dart   # once: writes the gitignored Firebase client files (Android, iOS, macOS)
scripts/with-env.sh flutter build apk --debug                    # ~6.5 min cold, ~226 MB (all ABIs, JIT)
adb install build/app/outputs/flutter-apk/app-debug.apk          # or: scripts/with-env.sh flutter run -d <device>
```

- **`google-services.json`**: the upstream Gradle file applies the Google Services plugin, which refuses to build without this file, and upstream does not ship it. The Xcode projects likewise list `ios/Runner/GoogleService-Info.plist` and `macos/Runner/GoogleService-Info.plist` as resources. `scripts/generate_google_services.dart` derives all three from the matching options in the upstream-tracked `lib/core/migrator/firebase_options.dart` (same Firebase project; these are public client identifiers, not secrets). Firebase is only used by the legacy-storage migrator. Do not create our own Firebase project.
- **NDK**: Flutter 3.47 and 3.50 require NDK `28.2.13676358`. Gradle's auto-install fails ("Package ndk not found"): in cmdline-tools 23.0, `sdkmanager` is a deprecated shim over the new `android` CLI, and the `;` in `ndk;<version>` gets split. Install it manually with the new syntax: `"$ANDROID_HOME/cmdline-tools/latest/bin/android.exe" --no-metrics sdk install ndk/28.2.13676358` (list packages with `... sdk list`). Do the same when a future Flutter needs another NDK.
- **Install the APK you just built**: an integration test run (`flutter test integration_test/...`) rebuilds `app-debug.apk` with the test entry point, so run `flutter build apk --debug` right before `adb install`. After installing on the Pixel, run `adb shell am force-stop app.openauthenticator`: the app process can start by itself behind the lock screen, and the user then opens it fresh.
- **Release builds** need upstream's signing key (`android/key.properties`, not in the repo), so only debug (or profile) builds are possible here.
- **App identity**: the build keeps the upstream `applicationId` `app.openauthenticator` (no `.dev` suffix, to avoid divergence). It cannot be installed over the Play Store app (signature mismatch). The official app was uninstalled from the dev Pixel on 2026-10-26 with the user's explicit consent. **Never uninstall or replace an installed `app.openauthenticator` on any device without asking**: uninstalling wipes its TOTP data.
- **Expected build warnings** (upstream-owned, left as is): Flutter 3.50 says it will soon drop Gradle 9.3.1, AGP 9.1.1 and Kotlin 2.4.10 (the versions upstream adopted in 2026-11), and that the app and three plugins (`ezkey_keystore`, `purchases_ui_flutter`, `simple_secure_storage_android`) apply the Kotlin Gradle Plugin instead of Built-in Kotlin, which future Flutter versions will reject. Upstream keeps `android.builtInKotlin=false`; the fork follows. `packages/ezkey_keystore/android/build.gradle.kts` repeats the AGP and Kotlin versions of `android/settings.gradle.kts`: update both together.
- **Screenshots**: `adb exec-out screencap -p` returns a black image when the screen is off or locked (`adb shell dumpsys power | grep mWakefulness`).

## Apple builds and EzKey QA (lab Mac)

Signed macOS debug builds: [`docs/apple-lab.md`](docs/apple-lab.md). EzKey checks favor the community instance and its dedicated Demo Device: [`docs/ezkey/community-qa.md`](docs/ezkey/community-qa.md).

## Lint / format

- `flutter analyze` (uses `flutter_lints` + the `riverpod_lint` analyzer plugin). Baseline: no issues.
- Format check: only on Dart files that differ from upstream (ours are formatted, upstream's are left as upstream has them; upstream uses an older formatter, so reformatting its files would create divergence):
  ```sh
  files=$( (git diff --name-only --diff-filter=d $(git merge-base HEAD upstream/main) -- '*.dart'; git ls-files --others --exclude-standard -- '*.dart') | sort -u); [ -z "$files" ] || scripts/with-env.sh dart format --output=none --set-exit-if-changed $files
  ```
  It compares with the merge base (the last upstream commit synced), so new upstream commits are not mistaken for the fork's changes. The empty guard matters: `dart format` with no paths formats the whole directory. Generated files (e.g. `lib/core/database/database.g.dart`) are gitignored, so `git diff` never lists them. Always run the formatter inside the repo, because it reads `page_width` from `analysis_options.yaml`; outside the repo it falls back to 80 columns.
- `dart format <files you changed>` (never `dart format .`, see "Upstream alignment"). The project sets `page_width: 200` and `trailing_commas: preserve` in `analysis_options.yaml`, so lines are long and existing trailing commas are kept.
- Style rules: upstream's lint set in `analysis_options.yaml` (stricter since the 2026-11 sync), which applies to the fork's code too. Locals are `final` with an explicit type when it is not obvious (`final AppDatabase database = ...`), single quotes, trailing commas, and every public member has a `///` doc comment. After a sync that adds rules, `dart fix --apply <fork folder>` brings the fork's code in line; never run it on upstream's code.
- The SDK constraint is `^3.14.0`; the code uses dot shorthands (`mode: .insertOrReplace`, `currentPlatform == .linux`). Material widgets come from the `material_ui` package (`package:material_ui/material_ui.dart`), not `package:flutter/material.dart`.

### Code quality pass (doctor-curated)

Keyword `doctor-curated` (#114): `scripts/with-env.sh dart scripts/quality_doctor.dart` runs pinned analyzers (dart_code_linter, jscpd, Detekt, Semgrep in Docker) on the fork's own code only, never upstream's, and writes one curated report to `build/quality/doctor.curated.md` (P1, P2, P3). It is a punctual report, not a CI gate, and not a task list. Before acting on it, read [`docs/code-quality.md`](docs/code-quality.md) § Compass: the default is to change nothing, P1 gets a fix, P2 waits until its code is touched for another reason (unless the code is sensitive and the finding shows a real problem), P3 gets nothing, and a pass ends when each P1 and P2 has a decision. Decide with the user: fix, suppress with a written reason in `config/quality/suppressions.json`, or leave; then record the decisions in a pass note under `docs/quality/`. New code follows its § Criteria for new code: our folders have stricter lint rules (their own `analysis_options.yaml`), and CI fails on a new P1 finding.

## Tests

Tests live under `test/` (fork-only addition, issue #12). Since the 2026-11 sync, upstream also declares `flutter_test` and keeps its own tests as flat files at the top of `test/` (`test/backup_test.dart`, ...); `flutter test` runs both, and the fork leaves upstream's files as they are.

```sh
scripts/with-env.sh flutter test                                        # all tests
scripts/with-env.sh flutter test test/utils/result/result_test.dart     # one file
scripts/with-env.sh flutter test --name 'to\(\) converts'               # by test-name regex
```

Conventions:
- `packages/ezkey_keystore/` is a local Android plugin (EzKey key store, ADR-0001). `flutter analyze` covers its Dart code and `test/ezkey/` tests it through a mocked channel; its Kotlin is only compiled by `flutter build apk` and only runs on a device or emulator.
- `test/` mirrors `lib/`: the tests for `lib/<path>/<name>.dart` go in `test/<path>/<name>_test.dart` (the `_test.dart` suffix is how `flutter test` finds them). Import code under test with `package:open_authenticator/...`. Tests of the fork's Dart scripts go in `test/scripts/<path>/` and import the script by relative path.
- Use `package:flutter_test/flutter_test.dart`, even for pure-Dart logic (it re-exports `package:test` and adds widget testing). One `group` per class or unit, and test names that state the behavior (`'to() keeps the same exception and stack trace'`).
- Arrange / act / assert, separated by blank lines. Same style as `lib/`: explicit local types, single quotes, `const` where possible.
- Test the documented contract, not implementation details. When adding tests for an important behavior, check that they can fail: temporarily break the code, see red, restore (`git restore`).
- Tests must be deterministic: no network, no real clock or randomness without injection, no device.
- Do not change upstream code to make it testable (see "Upstream alignment"). If something cannot be tested without a change, note it in the test plan instead.

### On-device tests (emulator first)

Fork-only addition (#16): `integration_test` (`sdk: flutter`) is in `dev_dependencies`; device tests live under `integration_test/` (same mirroring as `test/`). They run the real app process on an Android emulator or device, so they reach native code (the Keystore plugin) and, later, the UI.

- **Emulator (default, autonomous):** AVD `oa_api35` (API 35, `google_apis_playstore` x86_64, WHPX acceleration; no secure hardware: Android reports its Keystore keys as software, so their tier is `none`, #108). It is separate from the user's phone, so it can be wiped and reinstalled freely.
  ```sh
  "$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd oa_api35 -no-window -no-audio -no-boot-anim -gpu host -no-snapshot-save   # run in background; with -gpu swiftshader_indirect it crashed (exit 139) on screen transitions (#131)
  adb reconnect offline   # the emulator can stay "offline" in adb after booting; this fixes it without dropping the Pixel
  adb -s emulator-5554 shell getprop sys.boot_completed   # 1 when ready
  scripts/with-env.sh flutter test integration_test/ezkey/keystore_test.dart -d emulator-5554
  adb -s emulator-5554 exec-out screencap -p > shot.png   # screenshot (scratchpad) to check the UI
  ```
  Always pass `-d`: the Pixel is usually connected too. The emulator reaches a local EzKey stack at `http://10.0.2.2:8080`.
  Driving the real app by hand with `adb` (#131, notes in `docs/test-plan.md` § 6): `uiautomator dump` gives the labels except on the home screen (its countdown never lets it go idle: use screenshots), and Gboard splits `enrollmentProofToken` when `adb shell input text` types it before a `"`. A system Back with no keyboard open leaves the page; on the enroll page that burns the invitation.
- **Live EzKey stack:** `scripts/with-env.sh dart scripts/ezkey_lab.dart e2e --test <integration_test file>` creates the invitation and auth attempt on a running clean-start stack and saves screenshots under `build/ezkey-lab/screens/` (details: `docs/ezkey/integration.md` § Lab setup). Never run the stack's `clean-start.sh` yourself: it wipes its database.
- **adb from Git Bash:** prefix with `MSYS_NO_PATHCONV=1` when an argument is a device path (`/sdcard/...`), or Git Bash rewrites it to a Windows path.
- **One heavy device run at a time:** the emulator plus a Windows integration test exhausted the PC's memory during the first sync, and both were killed. Stop the emulator once its tests are done, before a Windows round.
- **Pixel (StrongBox, final checks):** only with the user's go-ahead; installing a build replaces the app on the phone (see "Android device build").
- **Fixed upstream: app stuck on "is locked" with a grayed Unlock button** (#98): it happened when the app started while the device was locked, with biometric app unlock. Upstream's 2026-11 fixes defer the prompt while the app is in the background (checked on the Pixel on 2026-11-22: started behind the lock screen, the prompt shows on unlock). For older builds: Logcat shows `BiometricPromptCompat: Unable to start authentication. Called after onSaveInstanceState()`. Before `am start`, check `adb shell dumpsys trust | grep deviceLocked` shows `deviceLocked=0`. To recover: `adb shell am force-stop app.openauthenticator` (keeps the data). The issue holds the diagnosis.
- Recreate the AVD if missing: `echo no | "$LOCALAPPDATA/Android/Sdk/cmdline-tools/latest/bin/avdmanager.bat" create avd -n oa_api35 -k "system-images;android-35;google_apis_playstore;x86_64" -d pixel_7` (needs `JAVA_HOME` from `dev-env.local`).

**CI** (fork-only, #75): `.github/workflows/ci.yml` runs on every PR to `main` and every push to it. A Linux job runs `pub get --enforce-lockfile`, the codegen, `flutter analyze`, the scoped format check and `flutter test`. A build matrix makes a debug build for Android, Linux, Windows, macOS and iOS (`--no-codesign`). The shared setup (Flutter from `.flutter-version`, the lock, the codegen) is `.github/actions/setup`. `.github/workflows/upstream-watch.yml` runs on Mondays (and on demand) and fails when upstream has commits that `main` does not have: a red run means "plan a sync", not a broken build. Pushing a workflow file needs a token with the `Workflows` permission. Upstream's `docs.yml` (docs dispatch) is left as is in the repo but disabled in the fork's Actions settings (2026-11-03): it needs upstream's secret and failed on every PR touching `docs/` or `lib/i18n/`. Re-enable it with `gh workflow enable docs.yml` if the fork ever gets a docs site; the fine-grained PAT cannot (no Actions write permission), so the user does it in the Actions UI.

## Architecture

**State management is Riverpod 3 everywhere** (hand-written providers, no codegen). `main.dart` sets up desktop windowing (`window_manager`), locale, optional Sentry, then `ProviderScope` → `TranslationProvider` → `OpenAuthenticatorApp`, which routes by name (`HomePage.name`, `IntroPage.name`, ...) and wraps the app in the unlock challenge, migrator and app-link listeners.

- `lib/core/` — domain + state (named `lib/model/` before upstream's 2026-11 refactor). Key pieces:
  - `totp/` — `Totp` (encrypted form) vs `DecryptedTotp`; `TotpRepository` (`totpRepositoryProvider`) is the main entry point for adding/updating/deleting TOTPs. Each mutation writes to the Drift DB, and when `StorageType.shared` is selected it also enqueues a backend push operation and updates the image cache.
  - `crypto/` — `Salt` + `DerivedKey` (from the master password) → `CryptoStore` (`cryptoStoreProvider`). TOTP secrets are encrypted at rest with it; changing the master password re-encrypts via the repository.
  - `database/` — single Drift `AppDatabase` (`build.yaml` registers it) with tables in `tables.dart` (part file). Schema migrations use drift's versioned steps: bump `schemaVersion`, run `dart run drift_dev make-migrations`, which updates `drift_schemas/app/drift_schema_vN.json` and `database.steps.dart` (generated, do not edit).
  - `backend/` — HTTP client for the sync backend: `request/` (split by domain), `authentication/` (session, OAuth-style providers, native web auth), `synchronization/` (push-operation queue persisted in the DB, periodic pull controller, and `StorageMigrator` for the local ↔ shared storage migration), `connectivity.dart`.
  - `settings/` — each setting is a `SettingsEntry<T>` (`AsyncNotifier` backed by prefixed `SharedPreferences`); subclass and override load/save for non-primitive types.
  - `backup/` — backup files (store and path handling).
  - `password_verification/` — master-password verification methods.
  - `app_unlock/` — unlock methods (none, local_auth, master password), the unlock state machine, and the platform `local_authentication/` code.
  - `migrator/` — one-off migration from the legacy Firebase-based storage (Firebase deps are slated for removal).
  - `purchases/` — "Contributor Plan" via RevenueCat (`purchases_flutter` on mobile/macOS, a Dart REST client for Windows/Linux).
  - `app_links/` — handlers for `otpauth://`, `openauthenticator://`, auth and purchase deep links.
- `lib/flows/` — multi-step user flows (`AppFlow` base) that orchestrate dialogs + model calls (account login, master password, storage migration, email confirmation...).
- `lib/pages/`, `lib/widgets/` — UI built on **forui** (not plain Material widgets) plus `AppScaffold`.
- `lib/utils/result/` — sealed `Result<T>` (`ResultSuccess` / `ResultError` / `ResultCancelled`) returned by most model operations; `handler.dart` turns a result into a toast/dialog plus optional Sentry reporting. Prefer returning `Result` over throwing across layers.
- `lib/i18n/` — slang with namespaces: one JSON file per namespace per locale (`en/`, `fr/`, `de/`, `it/`, `pt/`, `es/` since 2.1.3; EzKey has only `en` and `fr`, the others fall back to English); `en` is the base locale and keys are camelCase. Access through the generated `translations` object. Translations are community-maintained via the website, and changes to `lib/i18n/**` trigger the docs-site dispatch workflow (`.github/workflows/docs.yml`).

## Development workflow (this fork)

Decisions, trade-offs and design notes live in [`docs/`](docs/README.md) (index, writing rules, ADRs). Record a decision in the PR that applies it: a line in the owning document, or an ADR when there are real alternatives. Before proposing a change, read [`docs/decision-guide.md`](docs/decision-guide.md): it says when to ask the maintainer first and what to weigh.

Work happens on the fork `mgagp/openauthenticator` (`origin`). `upstream` is `openauthenticator-app/openauthenticator`, fetch-only (push URL disabled); sync by the method in [`docs/upstream-sync.md`](docs/upstream-sync.md), which ends with a retrospective. Never open PRs or issues against upstream: `gh` defaults to the parent repo on forks, so the default is pinned with `gh repo set-default mgagp/openauthenticator` — pass `--repo mgagp/openauthenticator` if in doubt. Contributing a change upstream is a separate, explicit decision.

**Upstream alignment (current goal, set 2026-10-26, issue #8).** In the short term this fork follows upstream exactly and only moves when upstream moves.
- App code (`lib/`, `bin/`, platform folders, `pubspec.yaml`) stays identical to `upstream/main`. Check with `git diff --stat upstream/main -- lib bin pubspec.yaml`.
- No initiative on dependencies, formatting or refactors of upstream code. Findings like discontinued packages get noted, not acted on.
- Fork-only additions are allowed when they do not touch upstream files: tooling (`scripts/with-env.*`, `dev-env.example`, `.flutter-version`), `CLAUDE.md`, `.claude/`, `docs/`, `pubspec.lock`, and new tests under `test/`. Upstream now declares `flutter_test` itself; the fork adds only `integration_test` and the EzKey entries to `pubspec.yaml` (ledger).
- **Single planned exception: EzKey integration** (#16). Approved divergence, with its reasons and alternatives, in [`docs/adr/0001-ezkey-integration-divergence.md`](docs/adr/0001-ezkey-integration-divergence.md): `ezkey_dart` as a pinned git dependency, the Android key store as a local plugin under `packages/`, EzKey code under `lib/ezkey/`, and upstream files touched for the UI the integration needs, each listed in [`docs/ezkey/integration.md`](docs/ezkey/integration.md) precisely enough to re-apply after an upstream sync. Changes are judged by how easily upstream can be re-integrated, not only by size: upstream is mature and its home screen is stable, so a structural change there is acceptable when the re-apply step is clear ([ADR-0003](docs/adr/0003-ezkey-on-the-home-screen.md)). Any further divergence is decided with the user and recorded the same way. No other exception.
- Revisit this rule explicitly with the user before diverging.

1. **Issue** — every unit of work starts with an issue (context, goal, acceptance criteria). Exception: trivial touch-ups (typos, small doc fixes) can go straight to a PR.
2. **Branch** — one per issue, from up-to-date `main`: `<type>/<issue>-<slug>`, e.g. `chore/1-dev-env-tooling`, `test/3-result-unit-test`. `<type>` is a conventional-commit type.
3. **Commits** — conventional commits in the repo's existing style: `type(scope): Capitalized past-tense summary.` (e.g. `chore(tooling): Added dev-env wrapper.`).
4. **PR** — to `main` of the fork. Title is a conventional commit (it becomes the squash commit and feeds the changelog); body has `Closes #n`, a summary, and the checks that were run with their results.
5. **Merge** — squash, except an upstream sync PR, which is merged with a merge commit so `main` keeps upstream's history ([`docs/upstream-sync.md`](docs/upstream-sync.md)). The `protect-main` ruleset allows both (PR required, no force push, no deletion; branches auto-delete on merge). When Claude merges, it passes `--squash` explicitly.
   - **Claude may merge** when the change's correctness is fully established by deterministic checks that were run and passed (`dart format --set-exit-if-changed`, `flutter analyze`, `flutter test`, a build when relevant): e.g. tests, generated/derived files, a lock update that follows an upstream sync and builds and passes, CI config.
   - **The user merges** anything whose correctness needs human judgment: app behavior and UI, crypto/auth/sync logic, security-sensitive or data-migration changes, and changes to this workflow or to `CLAUDE.md` itself.
   - When unsure which category applies, leave it to the user.

Checks run locally (through `scripts/with-env.*`) and in CI; the PR reports both. A PR whose CI is red is not merged.

## Packaging

`bin/` holds the generator scripts (`generate.dart`, `compile_svg.dart`, `generate_polkit_policy.dart`). Linux packaging lives in `flatpak/`, `snap/` and `scripts/{flatpak-build-publish,snap-build}.sh`; Windows MSIX config is in `pubspec.yaml` (`msix_config`). Changelog entries come from conventional commits via the `release` package (`docs`, `version`, `deps`, `flatpak` scopes are ignored). PR titles must use a conventional-commit prefix (CONTRIBUTING.md).
