# Third upstream sync, 2026-12 (#180)

Journal of the third upstream sync. Method: [`../upstream-sync.md`](../upstream-sync.md).

- **Range:** `upstream/main` from `5ca7130` to `12728f2`, 2 commits (2026-12-01).
- **Branch:** `chore/180-upstream-sync`, to merge with a merge commit.
- **Toolchain and dependencies:** unchanged.

## Size and merge (2026-12-05, a few minutes)

- `fa18d9f`: on Linux, fall back on a working icon theme when the current one cannot load GTK's fallback icons (`linux/my_application.cc`).
- `12728f2`: store screenshot captions can be overridden per format (`bin/screenshots/`).
- Trial merge and merge: no conflict. No change under `lib/`, so the ledger is untouched and there was no fork code to adapt.

## Check (2026-12-05, on the Mac)

- `flutter pub get --enforce-lockfile`, `flutter analyze`, scoped format check: clean. `flutter test --timeout 60s`: 398 passed, 2 skipped.
- Linux is only built by CI; the new code was not run on a Linux machine.
- Device rounds not run: nothing that runs on Android, Windows, macOS or iOS changed.

## Retrospective

To do with the maintainer after the merge.
