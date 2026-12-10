import 'package:ezkey_dart/ezkey_dart.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_authenticator/ezkey/identity.dart';
import 'package:open_authenticator/ezkey/messages.dart';
import 'package:open_authenticator/ezkey/widgets/middle_ellipsis_text.dart';
import 'package:open_authenticator/widgets/clickable.dart';

/// Shows one enrollment. The home zone and the EzKey page share it, so its identity changes in one
/// place.
class EzkeyEnrollmentTile extends StatelessWidget with FTileMixin {
  /// The enrollment.
  final EzkeyEnrollment enrollment;

  /// Whether to add the key tier and the server host.
  final bool showDetails;

  /// Whether to add the server host, to tell installations apart.
  final bool showServer;

  /// Triggered when the tile is pressed.
  final VoidCallback? onPress;

  /// The trailing widget.
  final Widget? suffix;

  /// Creates a new EzKey enrollment tile instance.
  const EzkeyEnrollmentTile({
    super.key,
    required this.enrollment,
    this.showDetails = false,
    this.showServer = false,
    this.onPress,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    final EzkeyIdentity identity = EzkeyIdentity.of(enrollment);
    // The host alone, without the scheme: the address the user recognizes.
    final String host = enrollment.authApiBaseUri.authority;
    final bool withServer = showDetails || showServer;
    return ClickableTile(
      prefix: const Icon(FLucideIcons.shieldCheck),
      title: Text(identity.purpose),
      subtitle: identity.summary.isEmpty && !withServer
          ? null
          : Column(
              crossAxisAlignment: .start,
              children: [
                // Up to two lines, so a long account or organization name stays readable (#170).
                if (identity.summary.isNotEmpty) Text(identity.summary, maxLines: 2, overflow: .ellipsis),
                // The key tier comes first and stays whole; a long host loses its middle, since its end
                // identifies the server.
                if (withServer)
                  EzkeyMiddleEllipsisText(
                    host,
                    key: const ValueKey('ezkey-enrollment-tile-server'),
                    prefix: showDetails ? '${ezkeyStorageTierLabel(enrollment.devicePrivateKeyStorageTier)} · ' : '',
                  ),
              ],
            ),
      onPress: onPress,
      suffix: suffix,
    );
  }
}
