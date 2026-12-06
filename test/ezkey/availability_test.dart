import 'package:flutter_test/flutter_test.dart';
import 'package:open_authenticator/ezkey/availability.dart';
import 'package:open_authenticator/utils/platform.dart';

void main() {
  group('ezkeyAvailable', () {
    late Platform platform;

    setUp(() => platform = currentPlatform);

    tearDown(() => currentPlatform = platform);

    test('is true on Android', () {
      currentPlatform = .android;

      expect(ezkeyAvailable, isTrue);
    });

    test('is true on macOS', () {
      currentPlatform = .macOS;

      expect(ezkeyAvailable, isTrue);
    });

    test('is false on every platform without a checked key store yet', () {
      for (final Platform other in Platform.values.where((value) => value != .android && value != .macOS)) {
        currentPlatform = other;

        expect(ezkeyAvailable, isFalse, reason: other.name);
      }
    });
  });

  group('ezkeyCanScan', () {
    late Platform platform;

    setUp(() => platform = currentPlatform);

    tearDown(() => currentPlatform = platform);

    test('is true only where the scanner has an implementation', () {
      for (final Platform value in Platform.values) {
        currentPlatform = value;

        expect(ezkeyCanScan, const {Platform.android, Platform.iOS, Platform.macOS}.contains(value), reason: value.name);
      }
    });
  });
}
