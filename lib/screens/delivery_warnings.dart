import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../delivery/delivery_controller.dart';
import '../l10n/generated/app_localizations.dart';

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
            _WarningCard(
              icon: Icon(Icons.battery_alert, color: theme.colorScheme.error),
              title: l10n.backgroundWarningTitle,
              body: l10n.backgroundWarningBody,
              action: l10n.allowInBackground,
              onAction: () => unawaited(background.allowInBackground()),
            ),
          if (distributor && risks.noDistributor)
            _WarningCard(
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

class _WarningCard extends StatelessWidget {
  const _WarningCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final Widget icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Card.filled(
        color: theme.colorScheme.secondaryContainer,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  icon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(body, style: theme.textTheme.bodyMedium),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(onPressed: onAction, child: Text(action)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
