import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../delivery/delivery_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'notice_card.dart';

/// The [DeliveryRisks] of Android's own connection, the lack of a
/// distributor only when [distributor] is set.
class DeliveryWarnings extends StatelessWidget {
  const DeliveryWarnings({
    super.key,
    required this.delivery,
    this.distributor = false,
  });

  final DeliveryController delivery;
  final bool distributor;

  static final _distributors = Uri.https(
    'unifiedpush.org',
    '/users/distributors/',
  );

  @override
  Widget build(BuildContext context) {
    final background = delivery.background;
    if (background == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: delivery.risks,
      builder: (context, risks, _) => Column(
        children: [
          if (risks.batteryOptimized)
            NoticeCard(
              icon: Icon(Icons.battery_alert, color: theme.colorScheme.error),
              title: l10n.backgroundWarningTitle,
              body: l10n.backgroundWarningBody,
              action: l10n.allowInBackground,
              onAction: () => unawaited(background.allowInBackground()),
            ),
          if (distributor && risks.noDistributor)
            NoticeCard(
              icon: Icon(Icons.info_outline, color: theme.colorScheme.primary),
              title: l10n.noDistributorTitle,
              body: l10n.noDistributorBody,
              action: l10n.findDistributor,
              onAction: () => unawaited(
                launchUrl(_distributors, mode: LaunchMode.externalApplication),
              ),
            ),
        ],
      ),
    );
  }
}
