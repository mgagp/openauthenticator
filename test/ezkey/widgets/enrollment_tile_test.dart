import 'package:ezkey_dart/ezkey_dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/ezkey/messages.dart';
import 'package:open_authenticator/ezkey/widgets/enrollment_tile.dart';
import 'package:open_authenticator/ezkey/widgets/middle_ellipsis_text.dart';
import 'package:open_authenticator/i18n/translations.g.dart';
import 'package:open_authenticator/themes.dart';

import '../support.dart';

/// A long ngrok host, like the lab's.
const String _longHost = 'goateed-unsightly-zebra-1234.ngrok-free.dev';

/// Returns [testEnrollment] 1 at [authApiBaseUrl], for [enrollmentName] in [tenantName].
EzkeyEnrollment _enrollment({String authApiBaseUrl = 'https://$_longHost', String enrollmentName = 'Alice Chen', String tenantName = 'Orbit'}) => EzkeyEnrollment.fromJson({
  ...testEnrollment(1, authApiBaseUrl: authApiBaseUrl).toJson(),
  'enrollmentName': enrollmentName,
  'tenantName': tenantName,
});

void main() {
  /// Shows [tile] in a column [width] pixels wide.
  Future<void> pumpTile(WidgetTester tester, EzkeyEnrollmentTile tile, {double width = 320}) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          builder: (context, child) => FTheme(data: greenTheme.light.touch, child: child!),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: FTileGroup(children: [tile]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The server line as shown.
  String shownServer(WidgetTester tester) => tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('ezkey-enrollment-tile-server')), matching: find.byType(Text))).data!;

  group('EzkeyEnrollmentTile', () {
    testWidgets('shows the server as its host, without the scheme', (tester) async {
      await pumpTile(tester, EzkeyEnrollmentTile(enrollment: _enrollment(authApiBaseUrl: 'https://auth.orbit.example'), showServer: true));

      expect(shownServer(tester), 'auth.orbit.example');
    });

    testWidgets('cuts the middle of a host too long for the tile, keeping its end', (tester) async {
      await pumpTile(tester, EzkeyEnrollmentTile(enrollment: _enrollment(), showServer: true), width: 450);

      final String shown = shownServer(tester);
      expect(shown, contains(EzkeyMiddleEllipsisText.ellipsis));
      expect(shown, startsWith('goat'));
      expect(shown, endsWith('ngrok-free.dev'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps a host that fits whole', (tester) async {
      await pumpTile(tester, EzkeyEnrollmentTile(enrollment: _enrollment(), showServer: true), width: 1000);

      expect(shownServer(tester), _longHost);
    });

    testWidgets('with details, keeps the key tier whole and cuts only the host', (tester) async {
      await pumpTile(tester, EzkeyEnrollmentTile(enrollment: _enrollment(), showDetails: true), width: 720);

      final String shown = shownServer(tester);
      expect(shown, startsWith('${ezkeyStorageTierLabel(DevicePrivateKeyStorageTier.strong)} · '));
      expect(shown, contains(EzkeyMiddleEllipsisText.ellipsis));
      expect(shown, endsWith('.dev'));
    });

    testWidgets('a screen reader hears the whole host', (tester) async {
      await pumpTile(tester, EzkeyEnrollmentTile(enrollment: _enrollment(), showServer: true), width: 260);

      expect(tester.widget<Text>(find.descendant(of: find.byKey(const ValueKey('ezkey-enrollment-tile-server')), matching: find.byType(Text))).semanticsLabel, _longHost);
    });

    testWidgets('lets a long summary take two lines, then cuts it', (tester) async {
      await pumpTile(
        tester,
        EzkeyEnrollmentTile(
          enrollment: _enrollment(enrollmentName: 'Alice Chen-Montgomery', tenantName: 'Orbit Industries International Holdings'),
        ),
      );

      final Text summary = tester.widget<Text>(find.textContaining('Alice Chen-Montgomery'));
      expect(summary.maxLines, 2);
      expect(summary.overflow, TextOverflow.ellipsis);
    });

    testWidgets('shows no server unless asked', (tester) async {
      await pumpTile(tester, EzkeyEnrollmentTile(enrollment: _enrollment()));

      expect(find.byKey(const ValueKey('ezkey-enrollment-tile-server')), findsNothing);
    });
  });

  group('EzkeyMiddleEllipsisText.fit', () {
    /// One unit of width per character.
    double length(String value) => value.length.toDouble();

    test('keeps a text that fits', () {
      expect(EzkeyMiddleEllipsisText.fit('auth.example.com', maxWidth: 16, measure: length), 'auth.example.com');
    });

    test('keeps as much as fits, giving the end two thirds', () {
      final String shown = EzkeyMiddleEllipsisText.fit('abcdefghijklmnopqrstuvwxyz', maxWidth: 10, measure: length);

      expect(shown, 'abc…uvwxyz');
      expect(shown.length, 10);
    });

    test('never cuts the prefix', () {
      expect(EzkeyMiddleEllipsisText.fit('abcdefghij', prefix: 'Strong · ', maxWidth: 15, measure: length), 'Strong · a…ghij');
    });

    test('shows only the ellipsis when nothing else fits', () {
      expect(EzkeyMiddleEllipsisText.fit('abcdefghij', maxWidth: 0, measure: length), '…');
    });
  });
}
