# Fourth upstream sync, 2026-12 (#194)

Journal of the fourth upstream sync. Method: [`../upstream-sync.md`](../upstream-sync.md).

- **Range:** `upstream/main` from `12728f2` to `f401172`, 9 commits (2026-12-10 and 2026-12-11), including release 2.1.4 (`bb61d8d`).
- **Branch:** `claude/project-thread-6jc681`, to merge with a merge commit.
- **Toolchain:** Flutter unchanged (3.50.1). Android: Gradle 9.3.1 to 9.5.0, AGP 9.1.1 to 9.3.1, Kotlin 2.4.10 to 2.4.20.

## Size (2026-12-30)

- Polish and Russian: app, store screenshots, Linux polkit policy (`14e8d63`, `6c93885`). The EzKey texts fall back to English there, as in the other languages without them.
- iOS permission prompts and macOS menu localized (`5b1e09d`).
- Bundled icon when the scanner flashlight is unavailable (`998f363`).
- Dependencies (`88261f3`): 24 locked versions move, mostly minor; `forui_assets`, discontinued, is gone (it was #4).
- Release and changelog commits (`52747a2`, `b46446e`, `bb61d8d`, `f401172`).

## Merge and toolchain (2026-12-30)

- No conflict, no moved file, no changed signature that the fork calls. The divergence is still the ledger.
- `packages/ezkey_keystore/android/build.gradle.kts` aligned on AGP 9.3.1 and Kotlin 2.4.20.
- `flutter pub get` needed no `pub upgrade`: the git dependencies (`purchases_dart`, `ezkey_dart`) keep their commits.

## Decisions

- **Two pull requests stay open during the sync:** #192 (test notes, draft) and #193 (EzKey zone). Both merge cleanly on top of it (trial merges), so they were parked rather than merged first.
- **EzKey tests against a server are left out.** The pinned `ezkey_dart` predates the server's current protocol, according to a reading of the server's code that was not tried; catching up is a separate piece of work. An enrollment or approval that fails would say nothing about this sync.
- **The Pixel is not available.** Android is covered by the CI build only.

## Check

- Cloud container (Linux), 2026-12-30: `flutter pub get --enforce-lockfile`, `flutter analyze` and the scoped format check are clean. `flutter test --timeout 60s`: 421 passed, 2 failed, the two upstream `chmod` tests (`image_cache_test`, `backup_test`) that cannot pass as root; CI runs them as a normal user.
- Windows 11, debug, 2026-12-30, from a separate worktree at `dbe50cb`: `upstream_round_test`, `upstream_restart_test` (`setup`, then `restart`) and `keystore_test` (4/4, tier `standard`) pass. The session was locked at first, which blocked U6 (clipboard); rerun unlocked, U6 passes. One `restart` failed because a password field held a text that is in neither the code nor the tests, probably typed on the PC while the test window had the focus; it passed when rerun. The debug data was saved and restored byte for byte.
- CI (run on `dbe50cb`; the later commits only touch docs and skip CI): every job is green. The first macOS and iOS jobs never started: no `macos-15-intel` runner was assigned in 15 minutes. #192 and #193 had hit the same on 2026-12-10. **Lesson?** The Intel runners, chosen because the arm64 ones were short, are now short too. The single rerun started at once and passed.
- MacBook, macOS 27.3, Xcode 27.0, 2026-12-30:
  - iOS debug build without signing: passes. The signed macOS debug build passes when started from the Mac's own Terminal; over `ssh` it stops at `codesign` (`errSecInternalComponent`), because the session has no access to the signing keychain. **Lesson?** Plan the signed build with the maintainer at the Mac.
  - `keystore_test`: 3 cases pass (Secure Enclave, tier `standard`). The orphan key cleanup case was left out: it would delete the keys of the real enrollments of the lab app.
  - The automated round was not run: it needs a fresh install, and the lab app holds data the maintainer chose to keep. By hand instead, over the existing data: the app opens and unlocks, the codes and the EzKey enrollments are still there, a click copies a code, and the menu bar is in French.
  - The deep signature check of the app fails on four embedded components (Sentry, FirebaseFirestoreInternal, grpcpp, openssl_grpc). The app runs. Cause not confirmed, and not compared with a build from before the sync.
- Not checked: Android on a device or emulator, the localized iOS permission prompts, EzKey against a server.

## Retrospective

With the maintainer, 2026-12-30, after the merge (#195). All three lessons are applied to the method ([`../upstream-sync.md`](../upstream-sync.md), step 8):

- **The signed macOS build starts from the Mac's own Terminal.** Over `ssh`, `codesign` cannot reach the signing keychain.
- **An app that holds data to keep gets a short check by hand** instead of the automated round, which needs a fresh install. It also tests the update over existing data.
- **Apple CI jobs that never get a runner are rerun once** before looking for a cause in the change.
