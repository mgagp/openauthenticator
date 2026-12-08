import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/i18n/translations.g.dart';
import 'package:open_authenticator/utils/platform.dart';
import 'package:open_authenticator/widgets/toast.dart';

/// The channel used to flag copied text as sensitive on Android.
const MethodChannel _sensitiveClipboardChannel = MethodChannel('app.openauthenticator.clipboard');

/// Copies text and confirms the result, including when another Windows app holds the clipboard.
/// A [sensitive] text (eg. a TOTP code) is hidden from Android's clipboard preview.
Future<void> copyText(BuildContext context, String text, {required String confirmation, bool sensitive = false}) async {
  try {
    if (sensitive && currentPlatform == .android) {
      await _sensitiveClipboardChannel.invokeMethod('setSensitiveText', {'text': text});
    } else {
      final data = ClipboardData(text: text);
      try {
        await Clipboard.setData(data);
      } on PlatformException catch (error) {
        if (error.code != 'Clipboard error') {
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await Clipboard.setData(data);
      }
    }
    if (context.mounted) {
      showSuccessToast(context, text: confirmation);
    }
  } on PlatformException catch (error) {
    if (context.mounted) {
      showErrorToast(context, text: translations.error.generic.withException(exception: error));
    }
  }
}
