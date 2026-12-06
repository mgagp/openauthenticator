# Apple builds on the lab Mac

Debug builds of the macOS app signed for local use (#169), with no change to upstream's project files. CI keeps building unsigned.

## Toolchain

`dev-env.local` holds `FLUTTER_ROOT`, the SDK of `.flutter-version`; the `flutter` on the Mac's `PATH` may be another version. No `JAVA_HOME` is needed for Apple builds. Then the codegen of `CLAUDE.md` § Setup and generated files, and `scripts/with-env.sh dart scripts/generate_google_services.dart`.

## Signed macOS debug build

```sh
XCODE_XCCONFIG_FILE="$PWD/scripts/apple/lab-signing.xcconfig" scripts/with-env.sh flutter build macos --debug
open "build/macos/Build/Products/Debug/Open Authenticator.app"
git restore macos     # the build rewrites the two Package.resolved
```

- **Why an override:** upstream's project signs with its own team and `app.openauthenticator`. An unsigned build cannot write to the data protection keychain and stops at the master password (`SecureStorageWriteException`, -34018).
- **Lab identifier:** `io.github.mgagp.openauthenticator`, applied to the `Runner` target only. It is another app for macOS, with its own data.
- **Once per team and Mac** (done on 2026-12-03): registering the App ID and the Mac needs `xcodebuild ... -allowProvisioningUpdates -allowProvisioningDeviceRegistration`, which `flutter build` does not pass:

```sh
XCODE_XCCONFIG_FILE="$PWD/scripts/apple/lab-signing.xcconfig" scripts/with-env.sh flutter build macos --debug --config-only
xcodebuild -workspace macos/Runner.xcworkspace -scheme Runner -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -xcconfig scripts/apple/lab-signing.xcconfig -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
```

Run that second command with the Flutter of `.flutter-version` first on `PATH`. Another maintainer sets their own team and identifier in the xcconfig.

## EzKey on Apple platforms

What is missing before macOS and iOS can join `ezkeySupportedPlatforms` ([ADR-0004](adr/0004-ezkey-multi-platform-posture.md) D1), as of 2026-12-06. macOS joined that day, by the maintainer's decision; the rows below stay to check by hand on it:

| Item | State | Needed |
|---|---|---|
| Device key store (#137) | written (`packages/ezkey_keystore/darwin`, shared by iOS and macOS) | nothing more for macOS |
| Contract test | passes on the MacBook (real Secure Enclave, tier `standard`, 2026-12-06) and on the iOS simulator (tier `none`) | an iPhone for iOS hardware proof (tier `standard`) |
| Enrollment input | scanning and pasting are written for both | a try on each; scanning on an iPhone |
| Confirmation before approvals | prompt messages written for both | a try on each; #177 (nothing to confirm with) to settle; Face ID needs #183 |
| Screens (E1 to E10) | shown on macOS, hidden on iOS | a round on macOS (needs an invitation from the maintainer); iOS once enabled |

## App Store path

Upstream ships iOS and macOS through the App Store, under `app.openauthenticator` and its own Apple team.

- **Validated here:** debug builds, macOS signed with the lab team and identifier, iOS on the simulator ([`test-plan.md`](test-plan.md) § 6).
- **Possible, not tried:** a development install on an iPhone with the lab team.
- **Not possible without upstream:** building, signing or updating the published app.
- **Set aside:** publishing the fork under an identifier of its own (#174, `README.md` § Direction).
- **Not validated:** account sign-in and synchronization (U16).

## Not covered

iOS devices, distribution signing and publication.
