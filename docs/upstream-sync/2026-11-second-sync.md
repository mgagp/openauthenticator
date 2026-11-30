# Second upstream sync, 2026-11 (#166)

Journal of the second upstream sync, kept as the work goes. Method: [`../upstream-sync.md`](../upstream-sync.md). Lesson candidates are marked **Lesson?** for the retrospective.

- **Range:** `upstream/main` from `db19409` (2026-11-20) to `5ca7130` (version 2.1.3+31), 19 commits.
- **Branch:** `claude/project-thread-64ycy3` (the session's branch), PR to `main`, to merge with a merge commit.
- **Toolchain:** unchanged, Flutter 3.50.1 / Dart 3.14.0.

## Size (2026-11-29, about 15 min)

- **What upstream did:** Spanish localization (`lib/i18n/es/`, Darwin `es.lproj`, MSIX `es`); an update notice for GitHub release builds (`ReleaseUpdateNotice`, active only with `--dart-define=GITHUB_RELEASE_ASSET`, so never in the fork's builds) and a release workflow; build and screenshot utilities (`bin/build.dart`, `bin/screenshots/`); fixes to toasts and dialogs (toast at bottom end on desktop, `AppDialog` lost its zero inset padding), to the logo picker, to crash-report noise and to Linux connectivity in snaps; a localized `SecureStorageWriteException` when the keychain refuses a write; the home page's floating add button became a `useFloatingAddButton` widget parameter.
- **Dependencies:** `purchases_flutter` / `purchases_ui_flutter` 11 → 12 (major, native on Android, iOS, macOS), new `clock`, `pub_semver`, `dbus`, dev `image`; minor bumps. Darwin projects and SwiftPM `Package.resolved` updated.
- **Trial merge:** one conflict, `lib/pages/home/page.dart`, on the ledgered `ezkeyHomeZones(...)` hook. No unledgered divergence.
- **Fork code touched by upstream's changes:** `paste_invitation_dialog.dart` uses `AppDialog` (inset padding change, visible on phones); `lib/ezkey/toast.dart` goes through upstream's toaster (new desktop alignment); `device_key_store.dart` catches `PlatformException` from its own channel, not from `CachedSimpleSecureStorage`, so the new `SecureStorageWriteException` does not change it.
- **Spanish:** `es` has no `ezkey.json`; slang falls back to the base locale, so EzKey shows in English in Spanish, as it already does in German, Italian and Portuguese.

## Merge, lock, codegen (2026-11-29, about 10 min)

- Conflict resolved by taking upstream's `if (useFloatingAddButton)` inside the hook. `git diff upstream/main -- lib bin pubspec.yaml` outside `lib/ezkey/` and the EzKey translations shows exactly the ledger.
- `flutter pub get`: 20 packages changed. `purchases_dart` (git, no `ref`) stayed at its locked commit, which still resolves with `purchases_flutter` 12.
- Codegen ran in the cloud container after installing GTK/X11/Xi headers for `cnativeapi`'s build hook (known from the first sync). `flutter analyze`: no issues. Scoped format check: clean.

## Fork code adapted (2026-11-29, about 15 min)

- `flutter test --timeout 60s`: 6 failures.
  - **4 in `test/pages/home/page_test.dart`** (the fork's test): `pumpAndSettle` timed out. Cause: upstream's countdown now reads `clock.now()` instead of `DateTime.now()`; in a widget test `clock` follows the fake time, so the countdown timer keeps scheduling frames and the tree never settles. Proved by reverting the two `clock.now()` lines locally (all 8 pass). Fixed in the test with a `settle` helper (two pumps), and checked it can fail (swapping the QR code and manual routes makes two tests red). **Lesson?** A change to time handling in upstream widgets shows up in the fork's widget tests as hangs, not as assertion failures.
  - **2 in upstream's own tests** (`image_cache_test.dart`, `backup_test.dart`): they simulate undeletable files with `chmod a-w`, which root ignores. The cloud container runs as root; CI does not. Environment artefact, no change.

## Check: CI and Windows (2026-11-29)

- **CI** on the PR: analyze/format/test, Android, Linux and Windows builds green at the first push.
- **Windows (Rootbeer), about 15 min of machine time:** `pub get --enforce-lockfile` OK, codegen OK (`build_runner` 73 s, 622 outputs; `CLAUDE.md` said 375, updated), analyze clean, `flutter test --timeout 60s` 398 passed / 2 skipped (the two `chmod` tests are Linux-only; CI runs them as non-root and passed), `flutter build windows --debug` OK (100 s, warm cache). The debug data of the PC was saved before the device tests and restored after (`scripts/windows_round_data.ps1`).
  - `upstream_round_test`: OK (87 s). Key store contract test: 4/4 (tier `standard`).
  - `upstream_restart_test` setup, run right after the round: failed at U14 (two backups listed, the round keeps its own). Setup expects a fresh install, as its header says; from an emptied state, setup and restart pass (U6, U8, U14 listed 1 → 0, U11, U19, U9). **Lesson?** Running setup right after the round is an easy mistake; the test plan could say "empty the data between the round and setup".
  - New build output: "Nuget.exe not found, trying to download or use cached version." on each Windows build, harmless.

## Check: Android emulator (2026-11-29)

- **Key store contract test:** the first run failed to compile (`cannot find symbol io.sentry.flutter.SentryFlutterPlugin` in `GeneratedPluginRegistrant.java`): the local `build/sentry_flutter/` was left from Sentry 10.5, and the sync moved it to 10.7. Deleting that build folder fixed it; then 4/4 (tier `none`, as expected on the emulator). CI starts clean, so it cannot see this. **Lesson?** After a sync that bumps an Android plugin, delete `build/<plugin>/` (or `flutter clean`) before the first local build; added to the method.
- **`upstream_round_test`:** U1 (intro, empty home), U3 (manual TOTP) and U5 (code equals the reference) pass; it stops at U7, which uses the desktop menu. The round is written for desktop; the Android round stays partly manual (#151).
- **Screens** (debug APK, 200 s build): home with the + button and the EzKey zone; the "Add a TOTP" dialog now has side margins of about 10 % (upstream removed `AppDialog`'s zero inset padding), which reads better on a phone; the manual entry page is fine.
- **Seen, not caused by this sync:** on the third intro page ("Synchronize your TOTPs"), the title runs under the status bar with widely spaced lines. Upstream did not touch the intro in this range, so it predates the sync; upstream's UI, left as is (the fork does not open issues upstream).

## Check: the Mac (2026-11-29)

- **Upstream fixed last sync's Apple finding:** its `e1bb30e` updates the four `Package.resolved` files and raises `MACOSX_DEPLOYMENT_TARGET` to 12.0, the two lags noted in the first sync.
- `~/github/openauthenticator-sync` held two uncommitted iOS `Package.resolved` from the first sync; set aside with `git stash push -m "pre-sync-2 Package.resolved"`, not dropped. Branch checked out, `pub get --enforce-lockfile` and codegen OK (61 s). Xcode 27.0, macOS 27.2.1.
- `flutter build ios --simulator --debug`: OK (141 s). Installed and launched on an iPhone 18 Pro simulator: the intro shows, in French, with no visible error.
- `flutter build macos --debug`: fails on signing without a local profile ("No profiles for 'app.openauthenticator'"); with `FLUTTER_XCODE_CODE_SIGNING_ALLOWED=NO FLUTTER_XCODE_CODE_SIGNING_REQUIRED=NO` in the environment, as CI does, it builds (63 s) and the app starts. No screenshot over ssh (no screen-recording access).
- The builds rewrote the four `Package.resolved` with patch-level resolutions only (sentry-apple-binaries 9.35 → 9.36, purchases-ios-spm 5.103.1 → 5.103.2, purchases-hybrid-common 20.10 → 21.0); restored, tree clean.
- **CI:** all five builds green.

## Merge (2026-11-29)

PR #167 merged by the maintainer with a merge commit (`155f7c6`), #166 closed. Moratorium lifted.

## Functional session with the maintainer (2026-11-30, about 1 h 30)

On `main` at `155f7c6`, the maintainer at the PC, the Pixel and the Mac.

- **Windows:** the debug install opened on "An error occurred while loading your crypto store": 0 TOTP, unlock method none and only the salt in the Credential Manager, left by older trials (the #49 password). The sync touched neither the crypto store loading nor the unlock code (`git diff --stat db19409 5ca7130 -- lib/core/crypto lib/core/app_unlock`: empty). Data saved (`build\pre-session-2026-11-30`) and cleared; the maintainer says local debug data are disposable. Then intro, manual TOTP, toast at the bottom right, logo picker: all conform.
- **Pixel:** 2.1.3 installed over 2.1.0 after checking the installed signature is the PC's debug key (`apksigner`), data kept. TOTPs, toast, dialog margins, EzKey zone: conform. Android 13+ also shows its own clipboard preview with the code in clear (#168, upstream finding).
- **EzKey end to end:** first try through `adb reverse` failed: the address field is prefilled with `https://`, so the app sent TLS to the stack's plain port (`HandshakeException` on the Pixel, `0x16 0x03 0x01` in the Auth API log). Second try was refused before any request (`scan.notAnInvitation`), most likely Gboard's code suggestion pasted the 6-digit code instead of the JSON (unproven: nothing is logged). Through ngrok: enrollment 122 bound and verified, sign-in approved (attempt 10, 26 s). Two binds before the success got 404 from another host (mistyped address). The three points are #172. **Lesson?** For a lab enrollment, ngrok with the prefilled `https://` is the smoothest path; `adb reverse` with `http://localhost` works only if the prefix is replaced.
- **Mac:** build and intro OK; the unsigned app stops at the master password with upstream's new `SecureStorageWriteException` (data protection keychain needs a team-signed app; the Mac has no signing identity). Not a regression; neither CI nor the first sync ever ran the macOS app. #169.
- **Readability remarks** from the maintainer: #170 (enrollment tile), #171 (Check button, with #165).

## Retrospective (2026-11-30)

Drafted by Claude; the maintainer agreed to apply the proposals.

**What worked**
- The method held: trial merge (one conflict, on the ledger), one issue, one PR, merge commit. About 1 h of active work to a green CI, then device checks.
- The fork's tests caught upstream's `clock` change as named hangs, quickly classified.
- Running the codegen and tests in the cloud container (Flutter cloned by tag) avoided waiting for the PC for the first checks.

**What cost more than expected**
- The device session hit its usage limit midway; the Mac and emulator checks moved by an hour.
- Local build state (stale `build/sentry_flutter/`, macOS signing) failed builds that CI passed.
- The Windows debug data were in an unexplained state, which looked like a regression until checked.

**Lessons, and where they went**
- Delete `build/<plugin>/` after a sync bumps an Android plugin; build macOS unsigned on the Mac: added to `upstream-sync.md` step 8.
- Clear the debug data between the round and `setup`: added to `test-plan.md` § 6.
- macOS can only be checked to the intro until development signing exists: `test-plan.md` notes, #169.
- A widget-time change upstream shows up as `pumpAndSettle` hangs: kept here; nothing to change in the method, which already runs tests with `--timeout 60s`.
- Set aside: running the PC and Mac device checks in parallel (the PC's memory rule stays), and a native Claude Code session on the Mac (#135 stays open for that).

The sync is finished.
