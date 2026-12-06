import 'dart:async';

import 'package:ezkey_dart/ezkey_dart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/core/app_unlock/methods/method.dart';
import 'package:open_authenticator/core/settings/app_unlock_method.dart';
import 'package:open_authenticator/ezkey/backup_inventory.dart';
import 'package:open_authenticator/ezkey/enrollment_store.dart';
import 'package:open_authenticator/ezkey/local_confirmation.dart';
import 'package:open_authenticator/ezkey/pages/enrollment_page.dart';
import 'package:open_authenticator/ezkey/pages/ezkey_page.dart';
import 'package:open_authenticator/ezkey/providers.dart';
import 'package:open_authenticator/ezkey/to_reenroll.dart';
import 'package:open_authenticator/i18n/translations.g.dart';
import 'package:open_authenticator/themes.dart';
import 'package:open_authenticator/utils/platform.dart';
import 'package:open_authenticator/widgets/dialog/confirmation_dialog.dart';

import '../support.dart';

/// Serves [enrollments] instead of the device stores.
class _FixedEnrollments extends EzkeyEnrollmentsNotifier {
  /// The enrollments.
  final List<EzkeyEnrollment> enrollments;

  /// Creates a new fixed enrollments instance.
  _FixedEnrollments(this.enrollments);

  @override
  FutureOr<List<EzkeyEnrollment>> build() => enrollments;
}

/// Keeps the approval protection in memory instead of the shared preferences.
class _StandardSecurity extends EzkeyApprovalSecurityEntry {
  @override
  FutureOr<EzkeyApprovalSecurity> build() => EzkeyApprovalSecurity.standard;
}

/// Serves a fixed app unlock method id.
class _FixedUnlockMethod extends AppUnlockMethodSettingsEntry {
  /// The chosen method id.
  final String methodId;

  /// Creates a new fixed unlock method instance.
  _FixedUnlockMethod(this.methodId);

  @override
  FutureOr<String> build() => methodId;
}

void main() {
  late Platform platform;
  late InMemorySecureValues values;

  setUp(() {
    platform = currentPlatform;
    values = InMemorySecureValues();
  });

  tearDown(() => currentPlatform = platform);

  /// Shows the EzKey page of a device that holds [enrollments].
  Future<void> pumpPage(WidgetTester tester, {List<EzkeyEnrollment> enrollments = const [], String unlockMethod = NoneAppUnlockMethod.kMethodId, bool deviceCanConfirm = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ezkeyEnrollmentsProvider.overrideWith(() => _FixedEnrollments(enrollments)),
          ezkeyEnrollmentStoreProvider.overrideWith((ref) async => SecureEzkeyEnrollmentStore(values)),
          ezkeyApprovalSecurityProvider.overrideWith(_StandardSecurity.new),
          appUnlockMethodSettingsEntryProvider.overrideWith(() => _FixedUnlockMethod(unlockMethod)),
          ezkeyDeviceCanConfirmProvider.overrideWith((ref) async => deviceCanConfirm),
        ],
        child: TranslationProvider(
          child: MaterialApp(
            builder: (context, child) => FTheme(
              data: greenTheme.light.touch,
              child: child!,
            ),
            home: const EzkeyPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('EzkeyPage', () {
    for (final (String method, bool canConfirm, bool warns) in [
      (NoneAppUnlockMethod.kMethodId, false, true),
      (NoneAppUnlockMethod.kMethodId, true, false),
      (MasterPasswordAppUnlockMethod.kMethodId, false, false),
    ]) {
      testWidgets('says the master password will be asked: $warns (unlock method $method, device can confirm: $canConfirm)', (tester) async {
        await pumpPage(tester, unlockMethod: method, deviceCanConfirm: canConfirm);

        expect(find.textContaining(translations.ezkey.security.noDeviceLock), warns ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('with no enrollment, says so and shows no list', (tester) async {
      await pumpPage(tester);

      expect(find.text(translations.ezkey.page.empty), findsOneWidget);
      expect(find.text(translations.ezkey.page.enrollments), findsNothing);
    });

    testWidgets('lists the enrollments, and each one opens its page', (tester) async {
      await pumpPage(
        tester,
        enrollments: [
          testEnrollment(5),
          testEnrollment(6, integrationName: 'Internal Tools'),
        ],
      );

      expect(find.text(translations.ezkey.page.empty), findsNothing);
      expect(find.text(translations.ezkey.page.enrollments), findsOneWidget);
      expect(find.text('Orbit Console'), findsOneWidget);

      await tester.tap(find.text('Internal Tools'));
      await tester.pumpAndSettle();

      expect(tester.widget<EzkeyEnrollmentPage>(find.byType(EzkeyEnrollmentPage)).enrollment.enrollmentId, 6);
    });

    testWidgets('offers to scan or paste an invitation', (tester) async {
      currentPlatform = .android;

      await pumpPage(tester);

      expect(find.byKey(const ValueKey('ezkey-add-scan')), findsOneWidget);
      expect(find.byKey(const ValueKey('ezkey-add-paste')), findsOneWidget);
    });

    testWidgets('only offers to paste where nothing can be scanned', (tester) async {
      currentPlatform = .windows;

      await pumpPage(tester);

      expect(find.byKey(const ValueKey('ezkey-add-scan')), findsNothing);
      expect(find.byKey(const ValueKey('ezkey-add-paste')), findsOneWidget);
    });

    testWidgets('offers the approval confirmation setting, off by default', (tester) async {
      await pumpPage(tester);

      expect(find.text(translations.ezkey.security.confirm.title), findsOneWidget);
      expect(tester.widget<FCheckbox>(find.byType(FCheckbox)).value, isFalse);
    });

    testWidgets('shows no list to re-enroll when it is empty', (tester) async {
      await pumpPage(tester);

      expect(find.text(translations.ezkey.toReenroll.title), findsNothing);
    });

    group('with enrollments to re-enroll', () {
      setUp(() {
        EzkeyToReenrollStore(values).write([
          EzkeyInventoryEntry(
            enrollmentId: 3,
            authApiHost: 'auth.orbit.example',
            enrolledAt: DateTime.utc(2026, 10, 27, 12),
            integrationName: 'Orbit Console',
            tenantName: 'Orbit',
            enrollmentName: 'Alice Chen',
          ),
          EzkeyInventoryEntry(enrollmentId: 7, authApiHost: 'localhost:8080', enrolledAt: DateTime.utc(2026, 11, 2, 9, 30)),
        ]);
      });

      testWidgets('shows what the user and an administrator need to find each one', (tester) async {
        await pumpPage(tester);

        expect(find.text(translations.ezkey.toReenroll.title), findsOneWidget);
        expect(find.text(translations.ezkey.toReenroll.help), findsOneWidget);
        expect(find.text('Orbit Console'), findsOneWidget);
        expect(find.text('Alice Chen · Orbit'), findsOneWidget);
        expect(find.text('auth.orbit.example'), findsOneWidget);
        expect(find.textContaining(RegExp(r'2026.* ID 3$')), findsOneWidget);
        expect(find.text('localhost:8080'), findsOneWidget);
      });

      testWidgets('a screen reader finds each remove button by what it removes, and can activate it', (tester) async {
        await pumpPage(tester);

        expect(find.semantics.byLabel(translations.ezkey.toReenroll.remove.action(integration: 'localhost:8080')), findsOne);
        tester.semantics.tap(find.semantics.byLabel(translations.ezkey.toReenroll.remove.action(integration: 'Orbit Console')));
        await tester.pumpAndSettle();

        expect(find.text(translations.ezkey.toReenroll.remove.confirmTitle), findsOneWidget);
      });

      testWidgets('removes an entry once the user confirms, and keeps the others', (tester) async {
        await pumpPage(tester);

        await tester.tap(find.byKey(const ValueKey('ezkey-to-reenroll-remove-3')));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: find.byType(ConfirmationDialog), matching: find.text(MaterialLocalizations.of(tester.element(find.byType(ConfirmationDialog))).okButtonLabel)));
        await tester.pumpAndSettle();

        expect(find.text('Orbit Console'), findsNothing);
        expect(find.text('localhost:8080'), findsOneWidget);
        expect(EzkeyToReenrollStore(values).read().single.enrollmentId, 7);
      });

      testWidgets('keeps the entry when the user does not confirm', (tester) async {
        await pumpPage(tester);

        await tester.tap(find.byKey(const ValueKey('ezkey-to-reenroll-remove-3')));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: find.byType(ConfirmationDialog), matching: find.text(MaterialLocalizations.of(tester.element(find.byType(ConfirmationDialog))).cancelButtonLabel)));
        await tester.pumpAndSettle();

        expect(find.text('Orbit Console'), findsOneWidget);
        expect(EzkeyToReenrollStore(values).read(), hasLength(2));
      });
    });
  });
}
