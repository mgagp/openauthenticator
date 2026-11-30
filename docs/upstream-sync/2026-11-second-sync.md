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
- `flutter build macos --debug`: fails on signing without a local profile ("No profiles for 'app.openauthenticator'"); with `FLUTTER_XCODE_CODE_SIGNING_ALLOWED=NO FLUTTER_XCODE_CODE_SIGNING_REQUIRED=NO` in the environment, as CI does, it builds (63 s) and the app starts. No screenshot over ssh (no screen-recording access). It cannot go past the master password, though (see the device session below).
- The builds rewrote the four `Package.resolved` with patch-level resolutions only (sentry-apple-binaries 9.35 → 9.36, purchases-ios-spm 5.103.1 → 5.103.2, purchases-hybrid-common 20.10 → 21.0); restored, tree clean.
- **CI:** all five builds green.

## Device session with the maintainer (2026-11-30, after the merge)

`main` at `155f7c6` (the sync, merged as #167), checked on each target with the maintainer at the screens.

- **Windows, debug:** the PC's old debug data (left by earlier test sessions) opened on upstream's "error while loading your crypto store" screen: a stored salt, no stored derived key, no unlock method, 0 TOTPs. It was saved to `build/pre-session-2026-11-30` with `scripts/windows_round_data.ps1` and cleared; the maintainer then went through the intro on a fresh install. Toasts (bottom end on desktop) and the logo picker conform. In debug the + is the floating button and opens the "Add a TOTP" dialog on every platform (`useFloatingAddButton` and `onAddButtonPress` use `kDebugMode`); a release desktop build puts + in the header and opens the manual entry page. So the desktop add path is only representative in a profile or release build.
- **Pixel 7 Pro, debug:** the installed build (2.1.0-dev, versionCode 28) carried this PC's debug certificate (`apksigner` on the pulled APK, SHA-256 `5ce3db7a…1f28c1`, same as `debug.keystore`), so `adb install -r` of 2.1.3-dev (versionCode 31) kept the data. Copying a code conforms; Android 13+ then also shows its own clipboard preview with the code in clear, next to the app's toast: upstream code, recorded as #168 (label `upstream`).
- **EzKey end to end on the Pixel:** invitation 122 from `scripts/ezkey_lab.dart invite`, then enrollment bound and verified through the stack's ngrok tunnel (`bind`, `verify`, `pending`, `respond` all 200 in the ngrok inspector), StrongBox (`citadeld` lines at enrollment), and `attempt 122` approved on the phone in 26 s. Three failed tries came first, each explained by the input, none by the app:
  - `http://localhost:8080` over `adb reverse`: the Auth API logged a TLS ClientHello on its HTTP port and the app a `HandshakeException`, so the address sent was `https://localhost:8080`; the server dialog is pre-filled with `https://` (`lib/ezkey/actions.dart`).
  - "This is not an EzKey invitation" with no network call: the pasted text was not the JSON, most likely Gboard's suggested code chip (655174) instead of the invitation. A parse failure logs nothing, so this cannot be proved.
  - Two binds answered HTTP 404 that reached neither ngrok's inspector nor the Auth API: a mistyped tunnel host. The app then says the server could not process the request.
  Clearer messages for these three cases: #172.
- **EzKey readability on the phone** (the maintainer's fresh look): the enrollment tile cuts the name and the server address (#170: host only, name on two lines; horizontal scrolling was considered and rejected, since it fights the list's scroll and the tap that opens the details), and the "Check" button's shape differs from upstream's buttons (#171: keep the word, harmonize the shape; a round "?" was rejected, as "?" reads as help).
- **macOS, debug, unsigned:** the app passes the first intro step, then fails at the master password with upstream's new `SecureStorageWriteException` dialog. Cause: `codesign -dv` shows `Signature=adhoc`, no team and no entitlements; upstream's macOS secure storage (`simple_secure_storage_darwin` 0.2.4) writes to the data protection keychain, which refuses an app without a team identifier. The Mac has no signing identity and the Xcode project signs with upstream's team. Not a regression of the sync: an unsigned macOS build has never been able to run past this step, and CI only proves it compiles. Running it needs a development signature (#169). For this sync, macOS is checked up to the build and the intro; the iOS simulator and Android cover the shared code.
- **`build_runner` output count:** 622 outputs on the first run after switching branches, 401 on later runs (PC and Mac); the count depends on the cache, the duration is what matters.

**Lesson?** Candidates for the retrospective:
- A device's leftover debug data can hide what a sync changed (Windows crypto store screen): start device sessions from saved and cleared debug data.
- Debug builds differ from release on desktop in visible ways (floating +, add dialog): say which build a UI check needs.
- Unsigned Apple builds only prove compilation: the method's Mac step should say what an unsigned macOS app can and cannot check (#169).
- Pasting an invitation on a phone is fragile in the lab (keyboard suggestions, `https://` prefill, long tunnel hosts): #172 helps the user; the lab steps could also give the address to paste.
