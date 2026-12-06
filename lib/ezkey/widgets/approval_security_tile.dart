import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/core/app_unlock/methods/method.dart';
import 'package:open_authenticator/core/settings/app_unlock_method.dart';
import 'package:open_authenticator/ezkey/local_confirmation.dart';
import 'package:open_authenticator/flows/app_unlock_interaction.dart';
import 'package:open_authenticator/i18n/translations.g.dart';
import 'package:open_authenticator/pages/settings/entries/widgets.dart';

/// "Confirm before approvals": the user's approval protection, shown as an upstream settings
/// checkbox. Turning it off asks for a confirmation first (#34, #83).
///
/// On a device with nothing to confirm with and no app unlock method, the subtitle also says that the
/// master password will be asked (#177).
class EzkeyApprovalSecurityTile extends CheckboxSettingsEntryWidget<EzkeyApprovalSecurityEntry, EzkeyApprovalSecurity> {
  /// Creates a new EzKey approval security tile instance.
  EzkeyApprovalSecurityTile({
    super.key,
  }) : super(
         provider: ezkeyApprovalSecurityProvider,
         title: translations.ezkey.security.confirm.title,
         icon: FLucideIcons.fingerprint,
       );

  @override
  Widget? buildSubtitle(BuildContext context, WidgetRef ref, EzkeyApprovalSecurity? value) {
    final bool noUnlockMethod = ref.watch(appUnlockMethodSettingsEntryProvider).value == NoneAppUnlockMethod.kMethodId;
    final bool noDeviceLock = ref.watch(ezkeyDeviceCanConfirmProvider).value == false;
    final String text = translations.ezkey.security.confirm.subtitle;
    return Text(noUnlockMethod && noDeviceLock ? '$text\n${translations.ezkey.security.noDeviceLock}' : text);
  }

  @override
  bool isEnabled(EzkeyApprovalSecurity? value) => value == .confirmBeforeApprovals;

  @override
  void changeValue(BuildContext context, WidgetRef ref, bool newValue) =>
      ref.read(ezkeyApprovalSecurityProvider.notifier).change(newValue ? .confirmBeforeApprovals : .standard, context.appUnlockInteraction);
}
