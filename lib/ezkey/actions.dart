import 'package:ezkey_dart/ezkey_dart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/ezkey/messages.dart';
import 'package:open_authenticator/ezkey/pages/approval_page.dart';
import 'package:open_authenticator/ezkey/pages/enroll_page.dart';
import 'package:open_authenticator/ezkey/pages/scan_page.dart';
import 'package:open_authenticator/ezkey/providers.dart';
import 'package:open_authenticator/ezkey/toast.dart';
import 'package:open_authenticator/ezkey/widgets/paste_invitation_dialog.dart';
import 'package:open_authenticator/i18n/translations.g.dart';
import 'package:open_authenticator/widgets/dialog/text_input_dialog.dart';
import 'package:open_authenticator/widgets/waiting_overlay.dart';

/// Where to bind an invitation: [override] is the Auth API address the user typed, or `null` to use the
/// invitation's own.
typedef _ServerChoice = ({String? override});

/// The EzKey user actions, shared by the home zone and the EzKey page.
class EzkeyActions {
  /// The last Auth API address typed by the user, offered again for the next invitation.
  static String? _lastServerUrl;

  /// Forgets the last Auth API address typed, so a test starts as the app does.
  @visibleForTesting
  static void forgetLastServerUrl() => _lastServerUrl = null;

  /// Scans an invitation QR code, then adds the enrollment.
  static Future<void> addFromScan(BuildContext context, WidgetRef ref) async {
    final String? code = await EzkeyScanPage.scan(context);
    if (code != null && context.mounted) {
      await addEnrollment(context, ref, code);
    }
  }

  /// Asks the user to paste the invitation, then adds the enrollment.
  static Future<void> addFromText(BuildContext context, WidgetRef ref) async {
    final String? code = await EzkeyPasteInvitationDialog.prompt(context);
    if (code != null && context.mounted) {
      await addEnrollment(context, ref, code);
    }
  }

  /// Parses [rawCode], binds the invitation, then lets the user confirm on [EzkeyEnrollPage], which takes
  /// the place of the current route when [replaceRoute] is `true`.
  ///
  /// Returns whether [EzkeyEnrollPage] was opened: `false` when the code is not an invitation, the user
  /// cancelled, or binding failed (the user was told).
  static Future<bool> addEnrollment(BuildContext context, WidgetRef ref, String rawCode, {bool replaceRoute = false}) async {
    final EnrollmentCode? code = _parse(context, rawCode);
    if (code == null) {
      return false;
    }
    final _ServerChoice? server = await _chooseServer(context, ref, code);
    if (server == null || !context.mounted) {
      return false;
    }
    final EzkeyBoundEnrollment? bound = await _bind(context, ref, code, server.override);
    if (bound == null || !context.mounted) {
      return false;
    }
    await EzkeyEnrollPage.open(context, bound, replace: replaceRoute);
    return true;
  }

  /// Parses [rawCode] as an invitation, or says it is not one and returns `null`.
  static EnrollmentCode? _parse(BuildContext context, String rawCode) {
    try {
      return EnrollmentCode.parse(rawCode);
    } on EzkeyValidationException {
      // The kind and length only, never the content, which may hold a token: enough to tell afterwards a
      // keyboard suggestion (six digits) from a cut invitation (#172).
      debugPrint('EzKey: the content is not an invitation (${describeNotAnInvitation(rawCode)})');
      showEzkeyErrorToast(context, text: translations.ezkey.scan.notAnInvitation);
      return null;
    }
  }

  /// Describes [rawCode] for the log without revealing it: its kind and its length.
  @visibleForTesting
  static String describeNotAnInvitation(String rawCode) {
    final String trimmed = rawCode.trim();
    final String kind = switch (trimmed) {
      '' => 'empty',
      _ when RegExp(r'^\d+$').hasMatch(trimmed) => 'digits only',
      _ when trimmed.startsWith('{') => trimmed.endsWith('}') ? 'JSON-like object' : 'unclosed JSON-like object',
      _ when RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(trimmed) => 'URL',
      _ => 'other text',
    };
    return '$kind, ${trimmed.length} characters';
  }

  /// Decides where to bind [code]: at the invitation's address if this build accepts it, else at an
  /// address the user types when the invitation has none.
  ///
  /// Returns `null` to stop: the address was refused (the user was told) or the user cancelled.
  static Future<_ServerChoice?> _chooseServer(BuildContext context, WidgetRef ref, EnrollmentCode code) async {
    final String? authUrl = code.authUrl;
    if (authUrl == null) {
      final String? serverUrl = await askServerUrl(context, ref);
      return serverUrl == null ? null : (override: serverUrl);
    }
    if (await _acceptsServer(ref, authUrl)) {
      return (override: null);
    }
    // Said before binding: the SDK refuses such an address with the same exception as an invitation
    // already enrolled here, and the user should learn the real reason.
    if (context.mounted) {
      showEzkeyErrorToast(context, text: translations.ezkey.error.insecureServer);
    }
    return null;
  }

  /// Binds [code] at [serverUrl], or at the invitation's own address when it is `null`, while the user waits.
  ///
  /// Returns `null` when binding failed (the user was told) or the screen is gone.
  static Future<EzkeyBoundEnrollment?> _bind(BuildContext context, WidgetRef ref, EnrollmentCode code, String? serverUrl) async {
    try {
      final EzkeyAuthenticator authenticator = await ref.read(ezkeyAuthenticatorProvider.future);
      if (!context.mounted) {
        return null;
      }
      return await showWaitingOverlay(
        context,
        message: translations.ezkey.enroll.binding,
        future: authenticator.bindEnrollment(code, authApiBaseUrlOverride: serverUrl),
      );
    } on EzkeyException catch (ex) {
      debugPrint('EzKey bind failed: $ex');
      if (context.mounted) {
        showEzkeyErrorToast(context, text: ex is EzkeyValidationException ? translations.ezkey.error.alreadyEnrolled : ezkeyBindErrorMessage(ex));
      }
      return null;
    }
  }

  /// Claims the pending auth attempt of [enrollment], if any, and opens [EzkeyApprovalPage] for it.
  ///
  /// One enrollment at a time (ADR-0006): a claim is one-shot, so a check only touches the enrollment
  /// the user chose. Runs on user action only: EzKey has no push and rejects automatic polling (EzKey
  /// ADR-0002).
  static Future<void> checkPending(BuildContext context, WidgetRef ref, EzkeyEnrollment enrollment) async {
    final EzkeyAuthenticator authenticator = await ref.read(ezkeyAuthenticatorProvider.future);
    if (!context.mounted) {
      return;
    }
    PendingAuthAttempt? attempt;
    try {
      attempt = await showWaitingOverlay(
        context,
        message: translations.ezkey.attempt.check.checking,
        future: authenticator.checkPending(enrollment),
      );
    } on EzkeyException catch (ex) {
      debugPrint('EzKey pending check failed for enrollment ${enrollment.enrollmentId}: $ex');
      if (context.mounted) {
        showEzkeyErrorToast(context, text: ezkeyAttemptErrorMessage(ex));
      }
      return;
    }
    if (!context.mounted) {
      return;
    }
    if (attempt == null) {
      showEzkeySuccessToast(context, text: translations.ezkey.attempt.check.none);
      return;
    }
    debugPrint('EzKey claimed $attempt');
    await EzkeyApprovalPage.open(context, enrollment, attempt);
  }

  /// Whether this build's URL policy accepts [url] as the Auth API address (#109).
  static Future<bool> _acceptsServer(WidgetRef ref, String url) async {
    final EzkeyAuthenticator authenticator = await ref.read(ezkeyAuthenticatorProvider.future);
    return authenticator.urlPolicy.normalize(url) != null;
  }

  /// Asks for the Auth API address when the invitation does not carry one.
  static Future<String?> askServerUrl(BuildContext context, WidgetRef ref) async {
    final EzkeyAuthenticator authenticator = await ref.read(ezkeyAuthenticatorProvider.future);
    if (!context.mounted) {
      return null;
    }
    final String? url = await TextInputDialog.prompt(
      context,
      title: translations.ezkey.server.title,
      message: translations.ezkey.server.message,
      // Empty the first time: a prefilled `https://` turned a typed lab address into `https://host:8080`, a
      // TLS handshake on a plain port reported as an unreachable server (#172). The message says how the
      // address starts.
      initialValue: _lastServerUrl,
      keyboardType: TextInputType.url,
      validator: (value) {
        try {
          authenticator.urlPolicy.require(value?.trim() ?? '');
          return null;
        } on EzkeyValidationException {
          return translations.ezkey.server.invalid;
        }
      },
    );
    if (url == null) {
      return null;
    }
    _lastServerUrl = url.trim();
    return _lastServerUrl;
  }
}
