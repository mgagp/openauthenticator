# Test plan — Open Authenticator (fork)

Status: **draft v1 (2026-10-26)**, absolute angle only (the project for itself). A second pass will adjust it for the EzKey SDK integration, which gets its own plan.

## 1. Principles

- **Risk first.** In an authenticator, the worst failures are silent: a wrong code locks the user out of an account, and a broken decryption, backup or migration loses secrets. Tests go where a bug would be both likely and costly. UI polish comes last.
- **Proportional.** About 9.8k lines in `lib/model` (now `lib/core`), ~6k in `lib/widgets` + `lib/pages`. We aim for a small number of high-value tests per critical module, not coverage numbers.
- **Upstream alignment.** We test upstream code as it is, through its public API, without changing it to make it testable (see `CLAUDE.md`). When a seam is missing, the test is adapted or the gap is recorded here (§5).
- **Deterministic, host-only by default.** Tests run with `flutter test` on the dev machine (and later in CI): no network, no device, no real clock where it matters.
- **Accessibility through tests.** Screen-reader behaviour is checked with semantics-enabled widget tests (labels, actions, values), not by manual passes with TalkBack or VoiceOver.
- **No new test dependencies by default.** We use what is already resolved: `flutter_test`, `package:http/testing.dart` (`MockClient`), `fake_async`, `clock`, drift's in-memory database (`sqlite3` 3.x bundles its native library), and `SharedPreferences.setMockInitialValues`. Adding `mocktail` or similar is a decision to take with the user.

## 2. Test levels

| Level | Tooling | Used for |
|---|---|---|
| Unit (pure Dart) | `test`, `group`, `expect` | Value types, parsing, crypto, serialization |
| Integration (host) | drift `NativeDatabase.memory()`, fakes, `MockClient`, `ProviderContainer` with overrides | Repository, database, sync queue, settings, backend client |
| Widget | `testWidgets`, `pumpWidget` | A few critical screens/components (TOTP tile, add-TOTP form) |
| Device (manual for now) | debug build on the Pixel (`CLAUDE.md`, "Android device build") | Smoke test: launch, navigate, add a TOTP |

## 3. Map and priorities

Legend for effort: S < ½ day, M ≈ 1 day, L > 1 day.

### P1 — Core correctness (silent failures, pure logic)

| # | Target (`lib/…`) | What to test | Level | Effort |
|---|---|---|---|---|
| 1 | `core/totp/decrypted.dart` (`generator`, `generateCode`), `core/totp/algorithm.dart`, `core/totp/totp.dart` (defaults) | Our parameter mapping into `hashlib.TOTP`: base32 secret decoding, algorithm mapping (SHA1/256/512), digits, period, defaults. Code values against RFC 6238 vectors. | Unit | S |
| 2 | `core/app_links/otpauth_totp.dart` | `otpauth://totp/` parsing and building: issuer in label vs. `issuer=` param, URL encoding, missing/invalid secret, unknown algorithm, defaults, build → parse round trip. This is the import path for every QR code. | Unit | S |
| 3 | `core/crypto/` (`CryptoStore`, `DerivedKey`, `Salt`, `CryptoKey`) | AES-GCM encrypt → decrypt round trip; wrong key / tampered data → `null` (GCM authentication); `canDecrypt`; `checkPasswordValidity`; Argon2 derivation is deterministic for the same password + salt and differs otherwise. | Unit | S |
| 4 | `core/totp/json.dart`, `core/totp/totp.dart` | JSON round trip of `Totp` / `EncryptedData`; `tryFromJson` on malformed input; key names stable (shared with the backend and the backup format). | Unit | S |

### P2 — Persistence and data safety

| # | Target | What to test | Level | Effort |
|---|---|---|---|---|
| 5 | `core/database/` | Schema migration v1 → v2 with drift's schema tools (`drift_schemas/app/*.json` already exist; `drift_dev make-migrations` can generate the test scaffolding). Basic TOTP CRUD on an in-memory DB. | Integration | M |
| 6 | `core/backup/` (`store.dart`, `backup.dart`) | Create → restore round trip; wrong password → `InvalidBackupPasswordException`; corrupted file rejected; **a committed fixture backup file still restores**, which guards users' existing backups against format regressions. Note: `_create`/`_read` are private, so test through the store API with a temporary directory. | Integration | M |
| 7 | `core/totp/repository.dart` | Add / update / delete reach the DB; master-password change re-encrypts every TOTP, after which old-key decryption fails and new-key decryption works. Local storage only (no backend). | Integration | M |
| 8 | `core/settings/` | A primitive `SettingsEntry` load/save with mocked `SharedPreferences`; one non-primitive override; storage-type (local ↔ shared) migration logic in `storage_type.dart`, as far as it can run without a backend. | Integration | S–M |

### P3 — Synchronization and backend client

| # | Target | What to test | Level | Effort |
|---|---|---|---|---|
| 9 | `core/backend/synchronization/` (`queue.dart`, `push/operation.dart`, `push/result.dart`, `status.dart`) | Push queue: enqueue, ordering, persistence in the DB, retry/clear after a result. Pull merge behavior if it is isolated enough. | Integration | M–L |
| 10 | `core/backend/request/` (`request.dart`, `response.dart`, `error.dart`) | Request building and response/error parsing against `MockClient`: success, typed errors, HTTP failures, malformed JSON. | Unit/Integration | M |
| 11 | `core/backend/authentication/` (`session.dart`, providers) | Session persistence and refresh decisions, with a mocked HTTP layer. Native web auth flows are out of scope. | Integration | M |

### P4 — App behavior and UI (few, targeted)

| # | Target | What to test | Level | Effort |
|---|---|---|---|---|
| 12 | `core/app_links/` (`openauthenticator.dart`, `listener.dart`) | Deep-link routing: which handler a URI goes to. | Unit | S |
| 13 | `core/app_unlock/`, `core/password_verification/` | Unlock state machine for the master-password method; password-signature verification. `local_auth` is platform-bound and out of scope. | Unit/Integration | S–M |
| 14 | `utils/` (`uri_builder.dart`, `debounce.dart`, `result/handler.dart`) | Small utilities. Use `fake_async` for debounce. | Unit | S |
| 15 | `widgets/totp/` | The TOTP tile shows the code and the countdown for a known secret; the add-TOTP form validates its input. | Widget | M |

### Out of scope for now

- `core/purchases/` (RevenueCat, platform SDKs and REST client).
- `core/migrator/` (legacy Firebase migration, slated for removal upstream).
- Pages and dialogs beyond #15, golden-image tests, platform plugins (`local_auth`, `window_manager`, camera scanning).
- Device automation (`integration_test`, Maestro): revisit after P2. The manual device smoke test covers launch and navigation meanwhile.

## 4. Sequencing

1. **Lot 1 — P1 (#1–#4)**: four test files, pure Dart, fast. Each can be a test-only PR (Claude-mergeable when green).
2. **CI**: done in #75 (`.github/workflows/ci.yml`, described in `CLAUDE.md`). It runs the checks and the tests, and builds every platform.
3. **Lot 2 — P2 (#5–#8)**: introduces the shared test helpers (in-memory DB, fake secure storage, `ProviderContainer` setup) under `test/helpers/`.
4. **Lot 3 — P3**, then **P4** as needed.

## 5. Known constraints and open points

- **TOTP time is not injectable.** `hashlib.TOTP` reads `DateTime.now()`, and `DecryptedTotp` exposes no time parameter. Plan: test our mapping into the generator, and check codes against RFC 6238 vectors using hashlib's lower-level primitives at a fixed counter. `hashlib`'s own correctness is its maintainers' responsibility.
- **Generated `lib/app.dart`** (e.g. `Argon2Parameters`) must exist before tests compile. CI and fresh clones need the codegen steps first.
- **Argon2 cost.** If the production parameters make key derivation slow, crypto tests derive a key once per file (`setUpAll`).
- **Secure storage** (`simple_secure_storage`) is a platform plugin. Repository-level tests need a fake through provider overrides, which needs confirming in Lot 2.
- **Private APIs** (`Backup._create/_read`, …) are tested through their public callers only.
- **Backups, two upstream quirks, both fixed upstream in the 2026-11 sync (#148)** (#55): `BackupStore.import` used to fail with a `FileSystemException` while no backup was ever made (the pin in `test/core/backup/backup_test.dart` now checks that the import creates the directory), and the backup file-name regex was not anchored, so a file such as `1700000000000.bak.tmp` made the listing throw (now `^\d{13}\.bak$`).
- **Deep-link routing** lives in the private `_RouteWidgetState` in `lib/main.dart`: it handles `openauthenticator://` and `otpauth://totp/` links, once each through `consumeLink`, and ignores the others. It cannot be reached without the whole app, so `test/core/app_links/` pins the link types and the listener only (#55).
- **QR scanner** (`pages/scan.dart`): the camera is out of scope, but the page's decision is not. `test/pages/scan_test.dart` calls the `QrCodeScanner.onScan` callback with the scanned content and pins what follows: a valid `otpauth` URI opens the TOTP page (its label keeps the `Issuer:` prefix of the URI path), anything else shows `error.scan.noUri` and resumes scanning, EzKey invitations included (#64, before harmonization H6). Without a camera the scanner placeholder spins forever, so these tests pump fixed durations instead of `pumpAndSettle`.
- **Core upstream tests, seams used** (#76): the database and repository tests open upstream's own `AppDatabase()` in a temporary directory by mocking path_provider's channel (`getApplicationSupportDirectory`, `getTemporaryDirectory`). The settings tests swap `SharedPreferencesAsyncPlatform.instance` for the in-memory store, with `currentPlatform = .android`. The repository tests hold the salt and the derived key in memory instead of the secure storage plugin. Not covered yet: the backup that `changeMasterPassword` can take first, and a storage-type change to `shared`, which needs the backend and password verification (P3).

## 6. Full round (every platform)

One checklist for the whole app, run on each platform and deployment model upstream ships (#139). Android is the reference (#131); Windows (#132), macOS and the iOS simulator (#136) and Linux (#138) reuse it. Unit and widget tests (`flutter test`) stay the first line; this round checks the real app on a real target.

**How:** `auto` = an automated test on the target (`flutter test`, `integration_test/`); `emu` = by hand on the Android emulator, with screenshots; `device` = by hand on a physical device (the Pixel needs the user's go-ahead, debug build only, no build-type switch). On desktop, "by hand" means the app run with `flutter run -d <platform>`.

**Result cells:** `pass` / `fail #n` (the issue) / `n/a` (not offered on that platform) / `—` (not run yet) / `blocked` (with the reason in the notes), followed by the date (MM-DD, 2026).

### Upstream features

| # | Check | How (Android) | Android | Windows | macOS | iOS sim | Linux |
|---|---|---|---|---|---|---|---|
| U1 | First launch: intro slides, master password set, home empty | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (signed, #169) | pass 12-03 (auto) | — |
| U2 | Add a TOTP by camera scan of an `otpauth://` QR | device | pass 11-13 (Pixel) | n/a 11-23 (no scanner on desktop) | n/a 12-03 (no scanner on desktop) | n/a 12-03 (no camera in the simulator) | — |
| U3 | Add a TOTP by hand (secret, issuer, label, algorithm, digits, period) | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U4 | Add a TOTP from an `otpauth://` link opened from outside the app | emu (`adb shell am start -d`) | pass 11-13 | pass 11-23 (MSIX, running and cold start) | pass 12-03 (link sent to the running app) | blocked 12-03 (iOS gives the link to Apple Passwords) | — #182 |
| U5 | The code shown matches a reference generator, and the countdown rolls over | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U6 | Copy a code (tap, copy button setting) | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U7 | Edit a TOTP, then delete it | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U8 | Search (button setting, filter) | emu | pass 11-13 | pass 12-10 (auto; #145 fixed upstream) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U9 | Settings: theme, language, display options persist after a restart | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U10 | Change the master password; the TOTPs still decrypt | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U11 | App unlock: master password at start, wrong then right password | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U12 | App unlock: biometric / system authentication | device | pass 11-22 (Pixel, also started behind the lock screen: #98 fixed upstream) | pass 11-23 (Windows Hello) | pass 12-03 (Touch ID) | pass 12-03 (simulated Face ID) | —; not shown for a device, #183 |
| U13 | Backup now, then restore it after deleting a TOTP; wrong backup password refused | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U14 | Manage backups: list, delete | emu | fail #141 | pass 12-10 (auto; #141 fixed upstream) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U15 | Clear data: everything gone, back to the intro | emu | fail #141 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |
| U16 | Account sign-in (email link or a provider) and synchronization with the official backend | device | blocked 11-17 (account) | — | blocked 12-03 (account) | blocked 12-03 (account) | — |
| U17 | `openauthenticator://` link handling (debug "Input link" entry) | emu | blocked 11-17 (account) | partial 11-23 (routing through MSIX; sign-in return blocked: account) | partial 12-03 (routing; sign-in return blocked: account) | partial 12-03 (routing; sign-in return blocked: account) | — |
| U18 | Contributor Plan screen opens (no purchase) | emu | n/a (no RevenueCat key) | — | — | n/a (no RevenueCat key) | n/a (no RevenueCat key) |
| U19 | App restart keeps the TOTPs and settings | emu | pass 11-13 | pass 12-10 (auto) | pass 12-03 (auto) | pass 12-03 (auto) | — |

### EzKey (where `ezkeySupportedPlatforms` offers it)

| # | Check | How (Android) | Android | Windows | macOS | iOS sim | Linux |
|---|---|---|---|---|---|---|---|
| E1 | Key store contract (`keystore_test.dart`), tier read back from the key | auto | pass 11-13 | pass 12-10 (TPM, `standard`; EzKey still hidden) | — | — | — |
| E2 | Enroll, check, approve through the providers against the live stack (`live_stack_test.dart`) | auto | pass 11-13 | — | — | — | — |
| E3 | Enroll and approve through the screens (`enrollment_ui_test.dart`) | auto | pass 11-13 | — | — | — | — |
| E4 | Enroll by camera scan of the invitation QR | device | pass 11-13 (Pixel) | — | — | — | — |
| E5 | Approve with local confirmation; cancelled confirmation sends nothing; deny | device | pass 11-13 (Pixel) | — | — | — | — |
| E6 | Home zones: EzKey zone collapsed until the first enrollment, collapse, split | emu | pass 11-13 | — | — | — | — |
| E7 | Enrollment page, identity shown, removal | emu | pass 11-13 | — | — | — | — |
| E8 | Backup keeps the enrollment inventory; restore lists "to re-enroll" | emu | pass 11-13 | — | — | — | — |
| E9 | Clear data warns about enrollments and deletes their keys | emu | pass 11-13 | — | — | — | — |
| E10 | HTTPS-only server rule in a profile build | emu (profile) | partial 11-13 | — | — | — | — |
| E11 | EzKey hidden where it is not offered: the app is upstream's | — | n/a | pass 11-13 | pass 12-03 | pass 12-03 | — |

### Deployment models

| Platform | Upstream's package | What this fork can check |
|---|---|---|
| Android | Play Store APK / AAB, signed by upstream | Debug and profile APKs; release needs upstream's key |
| Windows | MSIX (Microsoft Store), `protocol_activation` registers the link schemes | Debug `.exe`; the debug build registered as an MSIX in Developer Mode (links, #132). A signed MSIX with a test certificate was not made: trusting the certificate needs admin rights, and it adds nothing for the links |
| macOS, iOS | App Store, upstream's Apple team | Debug builds; macOS signed with the lab team to run ([`apple-lab.md`](apple-lab.md)), unsigned only proves compilation (#135, #136) |
| Linux | Flatpak (Flathub), Snap | To decide (#138) |

### Notes per run

**After the second upstream sync (#166), 2026-11-29 and 30.** Windows: round, setup, restart and key store test pass; by hand, the toast now shows at the bottom right on desktop and the logo picker works. Pixel 7 Pro (2.1.3 installed over 2.1.0, data kept): TOTPs, toast at the bottom center, dialogs with side margins, EzKey zone; EzKey enrolled through ngrok and a sign-in approved. iOS simulator: intro shows. **macOS: only the build and the intro can be checked**: the unsigned debug app cannot write to the data protection keychain (`SecureStorageWriteException`, -34018) right after the master password; running it further needs development signing (#169). Android 13+ shows the copied code in clear in its clipboard preview (#168, upstream).

**After the fourth upstream sync (#194), 2026-12-30.** Windows: round, setup, restart and key store test pass (U6 needs the session unlocked). macOS (signed, existing data kept): by hand, unlock, codes, EzKey enrollments, copy and the French menu bar; key store test 3 of 4 cases (orphan cleanup left out, to protect real keys). Android: CI build only. Details: [`upstream-sync/2026-12-fourth-sync.md`](upstream-sync/2026-12-fourth-sync.md).

Record one dated paragraph per platform run: build, target, what was automated, failures with their issues, items left `—` and why.

**Android, emulator `oa_api35`, 2026-11-13 (#131).** Debug APK from `main` at 1104bf9, fresh install, driven with `adb` (taps, `uiautomator dump` for node labels, screenshots). Codes checked against an independent RFC 6238 computation from the emulator's clock: SHA1 6 digits (`otpauth://` link) and SHA256 8 digits (manual entry), across a 30 s rollover. Backup restored after deleting a TOTP; a wrong backup password shows "Invalid password entered". Master password changed, then "Save encryption / decryption key" turned off: at the next start the app asks for the password, refuses the old and a wrong one, and the new one decrypts both TOTPs.

Then: theme and the copy-button option survive a restart (U9; the language entry was not tried). EzKey in the real app, against the local stack (`scripts/ezkey_lab.dart invite` / `attempt`), with the debug manual entry: the server dialog, the identity before the code, enrollment, one approval (`ACCEPTED`) and one denial (`REJECTED`) through the home row's Check button. Approval Security was left at Standard, which asks for no confirmation; the confirmation prompt needs a device with a screen lock (E5, Pixel). Enrollment page with "Not hardware-protected" (the emulator's key tier is `none`, #108); collapse and split of the zones; backup with the EzKey note, local removal, restore lists "To re-enroll: 1" (E8); Clear data names the enrollment in its EzKey warning, then the app is back to the intro after a restart (E9; the key deletion itself is covered by unit tests, not observed here). `keystore_test.dart`: 3/3, `tier=none`, 8/16 high-S, all normalized (E1). Through `scripts/ezkey_lab.dart e2e`: `live_stack_test.dart` and `enrollment_ui_test.dart` pass (E2, E3; enrollments 11 and 10, revoked by the script). The manual enrollments 7 and 9 stay active on the local stack, since the app's removal is local only.

**Android, Pixel 7 Pro, 2026-11-13 (#131), with the maintainer's go-ahead and hands.** The same debug build (arm64) installed over the phone's debug app, data kept, French UI. Fingerprint unlock at a cold start (U12). Camera scan of a test `otpauth://` QR shown on the PC screen, then the TOTP deleted (U2). EzKey through the local stack (`adb reverse tcp:8080`): camera scan of a lab invitation (`round-131-pixel`, enrollment 12), server `http://localhost:8080`, code, enrollment `VERIFIED` (E4). With Approval Security set to confirm: Approve asked for the fingerprint and sent `ACCEPTED`; Approve with the fingerprint cancelled sent nothing, then Deny sent `REJECTED`, the only decision the server recorded for that attempt (E5). E10 stays partial: a profile build was not installed on the phone (debug only, to keep the enrollments of each build type apart).

Pixel notes:
- `adb exec-out screencap` returns a black image of the app on the Pixel (not on the emulator); nothing in the app's code or manifest sets `FLAG_SECURE`, cause not identified. The `uiautomator dump` of the home screen can be stale there: it kept showing "Enrôlement de cet appareil..." minutes after the home screen was back. Injected taps and text were also unreliable on that phone (a tap right after a dump is often lost), so the maintainer did the taps for E4 and E5.
- Upstream's TOTP + button has no accessibility label (empty `content-desc`), where the EzKey + says "Ajouter un enrôlement". Noted only.
- Lab leftovers: enrollment 12 (`round-131-pixel`) stays on the phone and active on the local stack.

Failures:
- U14, U15: #141 (upstream code; fixed upstream in the 2026-11 sync, #148, confirmed on Windows on 2026-11-22; the Android round was not rerun). Deleting a backup leaves it listed until the dialog is reopened, and Clear data with "delete your backups" throws `Concurrent modification during iteration`: the restart dialog never shows, and with several backups only the first is deleted.

Not run on the emulator: U2, U12, E4, E5's confirmation (camera, biometrics: Pixel, with the user's go-ahead); U16 and U17 (an account on the official backend); U18 shows the Contributor Plan entry disabled, since a build without upstream's RevenueCat key cannot reach the store. E10 in part: a profile build opens the scanner directly from the EzKey + (no manual entry outside debug, #38); refusing an `http://` server needs a scanned QR, so it is left for the Pixel (the rule itself is unit-tested, #109).

U16 and U17 stay blocked (maintainer's decision, 2026-11-17): they need an account on upstream's official backend, and this round creates no data there. They come back if the fork gets a test account or a self-hosted backend. The Android round is closed with this reason.

Observations, not failures:
- The same `otpauth://` link sent twice in one app session does nothing the second time: upstream consumes each link once (`AppLinksListener.consumeLink`). Use a different link for each try.
- The label keeps the `Issuer:` prefix of the link's path (`RoundTest:bob@example.com`), as already pinned by `test/pages/scan_test.dart`.
- Upstream's success and error toasts stay about 1 s; take the screenshot within a second.
- Tooling: Gboard rewrites `enrollmentProofToken` as `enrollment proof token` when `adb shell input text` types it followed by `"`, even after turning off its auto-correction on the emulator: type the invitation without the key, then insert the key in place. A system Back while no keyboard is open leaves the page (and burns an invitation on the enroll page).
- Tooling: `uiautomator dump` fails on the home screen (the countdown animation never lets the screen go idle), so check it with screenshots. The emulator (37.2.12, `-gpu swiftshader_indirect`) crashed three times with exit 139 and nothing in its log, twice right after a system Back that left Settings; with `-gpu host` (Intel Arc) it ran the rest of the round without a crash. The app's data survived each restart.

**Windows 11, debug, 2026-11-13 (#132).** The Windows app cannot be driven from outside: Flutter exposes no element to UI Automation there (the tree stops at `FLUTTERVIEW`), so mouse and keyboard injection would be the only way, and it takes over the desktop. Instead, `integration_test/round/upstream_round_test.dart` runs U1, U3, U5, U7, U13 and U15 in the real app process: `scripts/with-env.sh flutter test integration_test/round/upstream_round_test.dart -d windows` (about 1 min after the build). Passed twice in a row. Its window can be captured even when covered, with `PrintWindow` (`PW_RENDERFULLCONTENT`). Limits: U3 uses the default parameters, since the test could not open the algorithm select (Android covers SHA-256 / 8 digits); U13's wrong-password check only sees that nothing was restored; U15 keeps the backups, to stay off #141.

The test needs a fresh install of the debug build type. This PC had debug data from #49 (a master password nobody remembers), so the run saved the three `app.openauthenticator.debug_sss_*` entries of the Credential Manager (`CredEnumerate`, blobs included; a backup, removal and restore round trip was checked identical first) and the two debug files of `%APPDATA%\Skyost\Open Authenticator`, cleared what each try left, and put everything back afterwards. A profile build would also start clean (it uses `flutter.` preferences, `app.sqlite` and the `app.openauthenticator` namespace), but `flutter test` builds debug.

Windows observations:
- No EzKey zone on the home screen (E11), as `ezkeySupportedPlatforms` decides.
- Backups go to `Documents\Open Authenticator Backups (Debug)`, and Documents is redirected to OneDrive on this PC: upstream's backups, encrypted, are synced to the cloud without the app saying so. Noted only (upstream behaviour).
- On desktop, the TOTP actions are in a `...` menu on each tile, and a tap copies the code (no copy button).

**Windows 11, debug, 2026-11-22, after the first upstream sync (#148).** The three automated tests (round, then setup and restart) pass on upstream `db19409` with the session unlocked: U6 copy passes, `Manual` finds `ManualCo` (#145 fixed upstream), and a deleted backup leaves the list at once (#141 fixed upstream). The Windows column shows these results; the notes below are from the earlier runs.

**Windows 11, debug, 2026-11-17 (#132), second part.** Run while the maintainer was away and the session was locked.

- `integration_test/round/upstream_restart_test.dart` covers the items that need a restart, in two runs of the app: `--dart-define=ROUND_PHASE=setup` on a fresh install (U6, U8, U10, U9, U11, U14), then `ROUND_PHASE=restart` (U11 at start, U19, U9, U10 again; it ends by clearing the data). The shared steps moved to `round_helpers.dart`. The chain `upstream_round_test`, `setup`, `restart` passed from a clean state, about 3 min after the build. Clear the debug data between `upstream_round_test` and `setup` (`scripts/windows_round_data.ps1 -Action clear`): the round keeps its backups on purpose, and `setup` then lists two at U14 and fails (second sync, 2026-11-29).
- `scripts/windows_round_data.ps1` saves, clears and restores the PC's debug data around a run (`-Action list|save|clear|restore`; the restore is checked byte for byte). This run saved the maintainer's debug data first and put it back at the end.
- U6 blocked: Windows refuses the clipboard to every process while the session is locked (`OpenClipboard` error 5), and the app does not catch that error. The test probes the clipboard first and records U6 as blocked instead of failing. To redo with the session unlocked.
- U8: upstream's search lowercases the query but not the issuer or label, so `Manual` finds nothing for `ManualCo`, while `anual` finds it (#145, upstream code, all platforms). The filter itself works.
- U14: same as Android, #141 (the deleted backup stays listed until the dialog is reopened).
- Test tooling: after a refused password, `enterText` no longer replaces the text of the master password dialog's field, so the test sets it through the field's controller.

MSIX (U4, U17). Links only reach the Windows app through the MSIX package: `protocol_activation` in `msix_config` declares `rc-653ef11675`, `otpauth` and `openauthenticator`, and nothing registers them at runtime, so a plain `.exe` gets no links (by upstream's design). Without a certificate or admin rights, the package can be tried in Developer Mode from the debug build, with no change to `msix_config`:

```sh
scripts/with-env.sh dart run msix:build --debug --build-windows false      # writes AppxManifest.xml and the assets into build/windows/x64/runner/Debug
powershell -Command "Add-AppxPackage -Register build\windows\x64\runner\Debug\AppxManifest.xml"
powershell -Command "Get-AppxPackage 32411Skyost.OpenAuthenticator | Remove-AppxPackage"   # to remove it
```

- Checked on 2026-11-17: once registered, `HKEY_CLASSES_ROOT` has both schemes; opening an `otpauth://` or an `openauthenticator://` link starts the packaged app with the link as its argument; a second link while it runs starts a short-lived process that hands the link to the running instance and exits (`windows/runner/main.cpp`, `SendAppLinkToInstance`), leaving one process.
- Not seen: the result inside the app. Launched outside `flutter test` while the session was locked, the app's window stays hidden (the runner shows it after the first frame), packaged or not. U4 and U17 stay blocked until a run with the session unlocked.
- The package uses upstream's identity (`32411Skyost.OpenAuthenticator`), with no official app installed on this PC. It stays registered for the next run; remove it before installing the Store app.

The items left here were done on 2026-11-23 (next paragraph).

**Windows 11, debug, 2026-11-23 (#132), third part, with the maintainer at the PC.** `main` at 4571bd2 (after #147). Data saved and restored around the run with `scripts/windows_round_data.ps1`, which now also covers `shared_preferences.json` (see below).

- The links phase of `upstream_restart_test.dart` could not run: under `flutter test`, the app froze at start (white window, "Not Responding"), twice, and also without the Windows key store plugin, so not #147 (#153). The same build works with `flutter run`, as a plain `.exe` and through the package, so the maintainer did the intro by hand instead.
- U4: with the app running, an `otpauth://` link opened from outside (`Start-Process`) reaches it through the package and opens "Add a TOTP", filled in; once saved, the code matches an independent RFC 6238 computation (SHA1, 6 digits). With the app closed, a second link starts the packaged app with the link as its argument, and the same page opens. The label comes without its `Issuer:` prefix, as upstream does since the sync (`test/pages/scan_test.dart`).
- U17: `openauthenticator://purchases/success` reaches the running app and shows its success toast (no backend call). The sign-in return (`openauthenticator://auth/.../finish`) stays blocked: it needs an account on the official backend.
- U12: with "Enable local authentication" on, the next start shows "Open Authenticator is locked" and the Windows Hello prompt; after it, the home screen. On the first restart the maintainer did not notice the prompt and the app was unlocked when looked at; the second restart showed the prompt plainly, so this is not counted as a failure.
- U2: `n/a`: on desktop, upstream's + goes straight to manual entry (`_AddTotpDialog.isSupported` is mobile only); only a debug build offers the QR choice.
- The packaged app writes to the real `%APPDATA%\Skyost\Open Authenticator`, not to a per-package copy (nothing under `%LOCALAPPDATA%\Packages\32411Skyost.OpenAuthenticator_yhymjcmmmq0ba` but the system files).
- A debug build also writes `shared_preferences.json` (the profile and release file name) with its `flutterDebug.` keys, not only `shared_preferences_debug.json`; the app does not read the intro state from it (the intro still showed after a clear). The file has existed on this PC since 2026-11-03 and was not covered by the data script, so earlier rounds rewrote it; its content before them is lost (rate-my-app counters and the intro flag only). Upstream behaviour, noted only.

The Windows column of the upstream round is complete, except U16 and U18 (as on Android: account, RevenueCat key) and the automated rerun (#153, done below). The package stays registered for the next run; remove it before installing the Store app.

**Windows 11, debug, 2026-11-23 (#153), the freeze under `flutter test`.** `main` at 805a0e6. Data saved and restored around the runs with `scripts/windows_round_data.ps1`.

- Cause: a self-deadlock in nativeapi (`cnativeapi` 0.6.1, under upstream's `window_manager` 0.7), not in the app or #147. A native stack of the frozen main thread (`cdb -pv`, from WinDbg, installed with `winget install Microsoft.WinDbg`) shows `native_window_set_title_bar_style` (`main.dart`'s `titleBarStyle`) building the `WindowManager::GetInstance()` function-local static; its constructor walks the process's windows (`EnumWindows`) and, when the app window's state changed since `Window.createWithNativeWindow` wrapped it, reports the change through `GetInstance()` again. MSVC's static initialization then waits on the thread that holds it, itself: no CPU, white window, "Not Responding", VM service silent on the isolate. No other thread is in the library.
- Why only under `flutter test`: the integration test binding draws a first frame before the test calls `main()`, so the runner shows the window during the app's start-up. A normal start runs `main()` before the first frame. A probe test that starts the app right away froze 4 times out of 4; after one frame and 2 s, 2 out of 2 passed; started right away after building the manager first (`WindowManager.instance.hasWillShowHook()`), 4 out of 4 passed. The passes of 2026-11-22 had the same lock: the outcome depends on timing. The earlier lead on `shared_preferences.json` was a coincidence (the app reads `shared_preferences_debug.json`).
- Fix, in the tests only: `startApp()` in `integration_test/round/round_helpers.dart` builds the manager first on Windows, then calls `main()`; the round tests use it. Any new integration test that starts the app on Windows should do the same.
- Rerun: `upstream_round_test.dart`, then `upstream_restart_test.dart` with `setup`, `restart` and `links`, all pass from a clean state (53 s, 59 s, 17 s, 6 s after the build). U8 now also finds the TOTP with the issuer's capitals ("Manual"), and U14 no longer lists the deleted backup: both look fixed by the 2026-11 sync (#145, #141); not checked further here.
- Upstream finding, noted only: the deadlock is in nativeapi's code (leanflutter), reached through upstream's `main.dart`. Reporting it there is a separate decision.

**macOS 27, debug signed with the lab team, 2026-12-03 (#136).** Toolchain and signing: [`apple-lab.md`](apple-lab.md), with `XCODE_XCCONFIG_FILE` set for `flutter test … -d macos` too. The three automated tests pass (`upstream_round_test`, then `upstream_restart_test` with `setup` and `restart`). Between the first and `setup`, the kept backup makes `setup` fail at U14 (two listed): the app's container cannot be read from a terminal, so it was cleared through the app, with a temporary test not committed (unlock, "Clear data", delete the backups). By the maintainer: U4 (`open -a <app> 'otpauth://…'`), U12 (Touch ID: cancel keeps the app locked, the fingerprint unlocks it), U17 (`openauthenticator://purchases/success` shows its toast), E11 (no EzKey zone). The iOS simulator is not part of this entry.

**iOS 27 simulator (iPhone 17e), debug with the lab identifier, 2026-12-03 (#136).** Run on a simulator of its own, with `XCODE_XCCONFIG_FILE` set and `-d <udid>`. The three automated tests pass; run `setup` with `--no-uninstall`, otherwise `flutter test` removes the app and `restart` finds a fresh install. The simulator's keychain survives an uninstall: between runs, `xcrun simctl uninstall <udid> <bundle id>`, then `xcrun simctl keychain <udid> reset`. By hand: U12 (Face ID enrolled and matched with `notifyutil` in the simulator: an unknown face is refused, cancel keeps the app locked, a matching face unlocks it), U17 (`xcrun simctl openurl <udid> openauthenticator://purchases/success`, confirmed in the system prompt, shows its toast), E11 (no EzKey zone). U4: the app declares the `otpauth` scheme, but `simctl openurl` of such a link opens Apple's Passwords app; not tried on a device (#182). U12 passed without `NSFaceIDUsageDescription`, which a real iPhone requires (#183). U18: the Contributor Plan entry is disabled without upstream's RevenueCat key. E1 to E10 do not apply while EzKey is hidden on Apple platforms ([`apple-lab.md`](apple-lab.md) § EzKey on Apple platforms).

**Automated round on Android, 2026-12-05 (#151).** On an emulator of its own (`pixel_7`, API 37, on the Mac), since the round expects a fresh install and removes the app: never run it on a device or emulator holding data to keep. `upstream_round_test` (U1, U3, U5, U7, U13, U15), then `upstream_restart_test` with `setup` (U6, U8 to U11, U14; with `--no-uninstall`) and `restart` (U9, U11, U19). `restart` passes with the fix of #185, found by this round.

**Windows 11, debug, 2026-12-10 (#151), after the round learned the mobile gestures.** `main` at bd9cadd. The maintainer's debug data saved, cleared and restored around the runs (`scripts/windows_round_data.ps1`, restore checked byte for byte). `upstream_round_test` (53 s after the build), then, after clearing the data, `upstream_restart_test` with `setup` (59 s) and `restart` (17 s) all pass: the desktop path of the helpers still works. `links` was not rerun (it needs the MSIX package and a person to open the links). `keystore_test.dart` passes (4/4, tier `standard` on the TPM, 7/16 high-S).

