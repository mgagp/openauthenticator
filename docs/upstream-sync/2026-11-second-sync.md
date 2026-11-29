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
