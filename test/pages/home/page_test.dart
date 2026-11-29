import 'dart:async';

import 'package:ezkey_dart/ezkey_dart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/core/app_unlock/methods/method.dart';
import 'package:open_authenticator/core/app_unlock/state.dart';
import 'package:open_authenticator/core/backend/synchronization/queue.dart';
import 'package:open_authenticator/core/backend/synchronization/status.dart';
import 'package:open_authenticator/core/crypto/salt.dart';
import 'package:open_authenticator/core/crypto/store.dart';
import 'package:open_authenticator/core/settings/display_copy_button.dart';
import 'package:open_authenticator/core/settings/display_search_button.dart';
import 'package:open_authenticator/core/settings/storage_type.dart';
import 'package:open_authenticator/core/totp/decrypted.dart';
import 'package:open_authenticator/core/totp/image_cache.dart';
import 'package:open_authenticator/core/totp/repository.dart';
import 'package:open_authenticator/core/totp/totp.dart';
import 'package:open_authenticator/ezkey/enrollment_store.dart';
import 'package:open_authenticator/ezkey/home_zone.dart';
import 'package:open_authenticator/ezkey/home_zone_state.dart';
import 'package:open_authenticator/ezkey/providers.dart';
import 'package:open_authenticator/i18n/translations.g.dart';
import 'package:open_authenticator/pages/home/page.dart';
import 'package:open_authenticator/pages/scan.dart';
import 'package:open_authenticator/pages/totp.dart';
import 'package:open_authenticator/themes.dart';
import 'package:open_authenticator/utils/platform.dart';

import '../../ezkey/support.dart';

// Characterization tests (#55): they pin upstream's home page as it is today, before the EzKey work
// changes its structure (#44, #32). A red test after an upstream sync or an EzKey change means the
// behaviour moved: check whether that was intended.

/// A TOTP repository that holds a fixed list, without the database.
class _FixedTotps extends TotpRepository {
  /// The TOTPs.
  final List<Totp> totps;

  /// Creates a new fixed TOTP repository instance.
  _FixedTotps(this.totps);

  @override
  FutureOr<List<Totp>> build() => totps;
}

/// A crypto store notifier that holds a fixed store, without the secure storage.
class _FixedCryptoStore extends CryptoStoreNotifier {
  /// The store, or `null` for none.
  final CryptoStore? store;

  /// Creates a new fixed crypto store notifier instance.
  _FixedCryptoStore(this.store);

  @override
  FutureOr<CryptoStore?> build() => store;
}

/// An app lock state that is always unlocked.
class _Unlocked extends AppLockStateNotifier {
  @override
  FutureOr<AppLockState> build() => AppLockState.unlocked;
}

/// The search button setting, fixed to shown.
class _SearchButtonShown extends DisplaySearchButtonSettingsEntry {
  @override
  FutureOr<bool> build() => true;
}

/// The copy button setting, fixed to shown.
class _CopyButtonShown extends DisplayCopyButtonSettingsEntry {
  @override
  FutureOr<bool> build() => true;
}

/// The storage type, fixed to local only.
class _LocalOnly extends StorageTypeSettingsEntry {
  @override
  FutureOr<StorageType> build() => StorageType.localOnly;
}

/// A synchronization controller that stays idle.
class _IdleSync extends SynchronizationController {
  @override
  SynchronizationStatus build() => SynchronizationStatus();
}

/// No EzKey enrollment.
class _NoEnrollments extends EzkeyEnrollmentsNotifier {
  @override
  FutureOr<List<EzkeyEnrollment>> build() => const [];
}

/// The EzKey zone state, kept in memory.
class _ZoneState extends EzkeyHomeZoneStateEntry {
  @override
  FutureOr<EzkeyHomeZoneState> build() => EzkeyHomeZoneState.auto;
}

void main() {
  late Platform platform;
  late CryptoStore cryptoStore;
  late List<String> pushedRoutes;

  setUpAll(() async => cryptoStore = await CryptoStore.fromPasswordInIsolate('password', Salt.generate()));

  setUp(() {
    platform = currentPlatform;
    currentPlatform = .android;
    pushedRoutes = [];
  });

  tearDown(() => currentPlatform = platform);

  /// Returns a decrypted TOTP with [label] and [issuer].
  Totp totp(String label, {String? issuer}) => DecryptedTotp.create(
    cryptoStore: cryptoStore,
    uuid: 'uuid-$label',
    secret: 'JBSWY3DPEHPK3PXP',
    label: label,
    issuer: issuer,
  )!;

  /// Shows the home page over [totps], with [store] as the crypto store.
  Future<void> pumpHome(WidgetTester tester, List<Totp> totps, {bool withCryptoStore = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          totpRepositoryProvider.overrideWith(() => _FixedTotps(totps)),
          cryptoStoreProvider.overrideWith(() => _FixedCryptoStore(withCryptoStore ? cryptoStore : null)),
          appLockStateProvider.overrideWith(_Unlocked.new),
          displaySearchButtonSettingsEntryProvider.overrideWith(_SearchButtonShown.new),
          displayCopyButtonSettingsEntryProvider.overrideWith(_CopyButtonShown.new),
          storageTypeSettingsEntryProvider.overrideWith(_LocalOnly.new),
          synchronizationControllerProvider.overrideWith(_IdleSync.new),
          pushOperationsErrorsProvider.overrideWith((ref) => Stream.value(const [])),
          totpResolvedImageProvider.overrideWith((ref, args) async => null),
          ezkeyEnrollmentsProvider.overrideWith(_NoEnrollments.new),
          ezkeyEnrollmentStoreProvider.overrideWith((ref) async => SecureEzkeyEnrollmentStore(InMemorySecureValues())),
          ezkeyHomeZoneStateProvider.overrideWith(_ZoneState.new),
        ],
        child: TranslationProvider(
          child: MaterialApp(
            builder: (context, child) => FTheme(
              data: greenTheme.light.touch,
              child: FToaster(child: child!),
            ),
            home: const HomePage(),
            onGenerateRoute: (settings) {
              pushedRoutes.add(settings.name!);
              return MaterialPageRoute(builder: (context) => const SizedBox.shrink(), settings: settings);
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Lets a tap and its dialog or route animation finish.
  ///
  /// `pumpAndSettle` would never return: the TOTP countdown reads `clock.now()` (upstream, 2.1.3), which follows the test's fake time, so its timer keeps scheduling frames.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Removes the page, so that the TOTP countdown timers stop before the test ends.
  Future<void> unpump(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  group('HomePage', () {
    testWidgets('lists every TOTP by its issuer and label', (tester) async {
      await pumpHome(tester, [totp('alice@example.com', issuer: 'Orbit'), totp('bob')]);

      expect(find.text('Orbit'), findsOneWidget);
      expect(find.text('alice@example.com'), findsOneWidget);
      expect(find.text('bob'), findsOneWidget);

      await unpump(tester);
    });

    testWidgets('puts the TOTP list in the EzKey zones on Android', (tester) async {
      await pumpHome(tester, [totp('alice@example.com')]);

      expect(find.byType(EzkeyHomeZones), findsOneWidget);
      expect(find.text('alice@example.com'), findsOneWidget);

      await unpump(tester);
    });

    testWidgets('shows the TOTP list without EzKey zones where EzKey is not available', (tester) async {
      currentPlatform = .windows;
      await pumpHome(tester, [totp('alice@example.com')]);

      expect(find.byType(EzkeyHomeZones), findsNothing);
      expect(find.text('alice@example.com'), findsOneWidget);

      await unpump(tester);
    });

    testWidgets('the add button offers a QR code or a manual entry, and opens the matching page', (tester) async {
      await pumpHome(tester, [totp('alice@example.com')]);

      await tester.tap(find.byIcon(FLucideIcons.plus).first);
      await settle(tester);

      expect(find.text(translations.home.addDialog.qrCode.title), findsOneWidget);
      expect(find.text(translations.home.addDialog.manually.title), findsOneWidget);

      await tester.tap(find.text(translations.home.addDialog.qrCode.title));
      await settle(tester);

      expect(pushedRoutes, [ScanPage.name]);

      await unpump(tester);
    });

    testWidgets('the manual entry opens the TOTP page', (tester) async {
      await pumpHome(tester, [totp('alice@example.com')]);

      await tester.tap(find.byIcon(FLucideIcons.plus).first);
      await settle(tester);
      await tester.tap(find.text(translations.home.addDialog.manually.title));
      await settle(tester);

      expect(pushedRoutes, [TotpPage.name]);

      await unpump(tester);
    });

    testWidgets('without a crypto store, offers to reset the master password instead of the list', (tester) async {
      await pumpHome(tester, [totp('alice@example.com')], withCryptoStore: false);

      expect(find.text(translations.home.noCryptoStore.message), findsOneWidget);
      expect(find.text(translations.home.noCryptoStore.resetButton), findsOneWidget);
      expect(find.text('alice@example.com'), findsNothing);

      await unpump(tester);
    });
  });

  // The search runs with semantics off: focusing any forui 0.25 text field trips a known semantics
  // assertion on Flutter 3.47 (#30, duobaseio/forui#1160, fixed in forui 0.26).
  group('HomePage search', () {
    /// Opens the search and types [query].
    Future<void> search(WidgetTester tester, String query) async {
      await tester.tap(find.byIcon(FLucideIcons.search).first);
      await settle(tester);
      await tester.enterText(find.byType(EditableText), query);
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('finds TOTPs whose label or issuer contains the query', semanticsEnabled: false, (tester) async {
      await pumpHome(tester, [totp('alice@example.com', issuer: 'orbit'), totp('bob', issuer: 'atlas')]);

      await search(tester, 'orb');

      expect(find.text('alice@example.com'), findsWidgets);
      expect(find.text('bob'), findsNothing);

      await unpump(tester);
    });

    testWidgets('matches the query whatever the case of the query and of the TOTP', semanticsEnabled: false, (tester) async {
      // Upstream fixed the case-sensitive search in the 2026-11 sync (#148, `9b6d890`; was #145, harmonization H9).
      // It used to lowercase the query only, so a query with the issuer's capitals found nothing.
      await pumpHome(tester, [totp('alice@example.com', issuer: 'GitHub'), totp('bob', issuer: 'atlas')]);

      await search(tester, 'ALICE');

      expect(find.text('alice@example.com'), findsWidgets);

      await tester.enterText(find.byType(EditableText), 'GitHub');
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('alice@example.com'), findsWidgets);
      expect(find.text('bob'), findsNothing);

      // A lower-case issuer is found with an upper-case query, and the other TOTP is filtered out.
      await tester.enterText(find.byType(EditableText), 'ATLAS');
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('bob'), findsWidgets);
      expect(find.text('alice@example.com'), findsNothing);

      await unpump(tester);
    });
  });
}
