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

## Not covered

iOS devices, distribution signing and the App Store: the fork is not published (`docs/README.md` § Direction).
