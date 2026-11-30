import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../delivery/delivery_controller.dart';
import '../l10n/generated/app_localizations.dart';
import '../protocol/models.dart';

/// What puts delivery at risk on Android while the app keeps its own
/// connection: battery optimization, which can cut it, and, when
/// [distributor] is set, the lack of a UnifiedPush distributor.
class DeliveryWarnings extends StatefulWidget {
  const DeliveryWarnings({
    super.key,
    required this.delivery,
    this.distributor = false,
  });

  final DeliveryController delivery;
  final bool distributor;

  @override
  State<DeliveryWarnings> createState() => _DeliveryWarningsState();
}

class _DeliveryWarningsState extends State<DeliveryWarnings> {
  late final AppLifecycleListener _lifecycle;
  bool _batteryOptimized = false;
  bool _noDistributor = false;

  static final _distributors = Uri.https(
    'unifiedpush.org',
    '/users/distributors/',
  );

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    widget.delivery.channel.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    widget.delivery.channel.removeListener(_check);
    _lifecycle.dispose();
    super.dispose();
  }

  void _check() => unawaited(_update());

  Future<void> _update() async {
    final delivery = widget.delivery;
    final background = delivery.background;
    var batteryOptimized = false;
    var noDistributor = false;
    if (background != null && delivery.channel.value == Channel.connection) {
      try {
        batteryOptimized = await background.batteryOptimized();
      } on Exception {
        // Unknown: no warning.
      }
      if (widget.distributor) noDistributor = !await delivery.hasDistributor();
    }
    if (!mounted) return;
    setState(() {
      _batteryOptimized = batteryOptimized;
      _noDistributor = noDistributor;
    });
  }

  @override
  Widget build(BuildContext context) {
    final background = widget.delivery.background;
    if (background == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      children: [
        if (_batteryOptimized)
          _WarningCard(
            icon: Icon(Icons.battery_alert, color: theme.colorScheme.error),
            title: l10n.backgroundWarningTitle,
            body: l10n.backgroundWarningBody,
            action: l10n.allowInBackground,
            onAction: () => unawaited(background.allowInBackground()),
          ),
        if (_noDistributor)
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
