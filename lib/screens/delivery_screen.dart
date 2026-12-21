import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../accounts/accounts_controller.dart';
import '../delivery/channel_controller.dart';
import '../delivery/delivery_controller.dart';
import '../delivery/push_connection.dart';
import '../delivery/relay_lists_controller.dart';
import '../delivery/unified_push.dart';
import '../desktop/desktop_shell.dart';
import '../l10n/generated/app_localizations.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import 'delivery_warnings.dart';
import 'relay_lists_cards.dart';
import 'when.dart';

enum _Test { idle, sending, sent, tooSoon, failed }

/// Whether notifications reach this device, and how (app.md, section 4.6).
class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({
    super.key,
    required this.delivery,
    required this.channels,
    required this.accounts,
    required this.lists,
    this.loginItem,
  });

  final DeliveryController delivery;
  final ChannelController channels;
  final AccountsController accounts;
  final RelayListsController lists;

  /// Set on a computer, where notifications arrive only while the app runs.
  final LoginItemSetting? loginItem;

  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  late final AppLifecycleListener _lifecycle;
  String? _distributor;
  _Test _test = _Test.idle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _loadDistributor();
        _loadLoginItem();
      },
    );
    widget.channels.channel.addListener(_loadDistributor);
    _loadDistributor();
    _loadLoginItem();
  }

  void _loadLoginItem() => unawaited(widget.loginItem?.load());

  @override
  void dispose() {
    widget.channels.channel.removeListener(_loadDistributor);
    _lifecycle.dispose();
    super.dispose();
  }

  void _loadDistributor() => unawaited(() async {
    final name = await widget.channels.distributorName();
    if (mounted) setState(() => _distributor = name);
  }());

  Future<void> _sendTest() async {
    setState(() => _test = _Test.sending);
    _Test result;
    try {
      await widget.delivery.sendTest();
      result = _Test.sent;
    } on ApiException catch (error) {
      result = error.statusCode == 429 ? _Test.tooSoon : _Test.failed;
    } on Exception {
      result = _Test.failed;
    }
    if (mounted) setState(() => _test = result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final delivery = widget.delivery;
    final channels = widget.channels;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final testResult = switch (_test) {
      _Test.idle || _Test.sending => null,
      _Test.sent => l10n.testSent,
      _Test.tooSoon => l10n.testTooSoon,
      _Test.failed => l10n.testFailed,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.deliveryTitle)),
      body: ListView(
        padding: EdgeInsets.only(
          top: 8,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          DeliveryWarnings(channels: channels, distributor: true),
          RelayListsCards(lists: widget.lists, accounts: widget.accounts),
          ValueListenableBuilder(
            valueListenable: delivery.lastArrival,
            builder: (context, at, _) => ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(l10n.lastNotification),
              subtitle: Text(
                at == null
                    ? l10n.lastNotificationNone
                    : formatWhen(context, at),
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: channels.channel,
            builder: (context, channel, _) => ListTile(
              leading: const Icon(Icons.swap_vert),
              title: Text(l10n.channelTitle),
              subtitle: _ChannelText(
                channels: channels,
                channel: channel,
                distributor: _distributor,
              ),
            ),
          ),
          if (widget.loginItem case final loginItem?)
            ValueListenableBuilder(
              valueListenable: loginItem,
              builder: (context, atLogin, _) => atLogin == null
                  ? const SizedBox.shrink()
                  : SwitchListTile(
                      secondary: const Icon(Icons.power_settings_new),
                      title: Text(l10n.openAtLogin),
                      subtitle: Text(
                        defaultTargetPlatform == TargetPlatform.macOS
                            ? l10n.openAtLoginNote
                            : l10n.openAtLoginNoteTray,
                      ),
                      value: atLogin,
                      onChanged: (value) => unawaited(loginItem.set(value)),
                    ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.testHint, style: muted),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.send_outlined),
                  label: Text(l10n.sendTest),
                  onPressed: _test == _Test.sending
                      ? null
                      : () => unawaited(_sendTest()),
                ),
                if (testResult != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      testResult,
                      style: _test == _Test.sent
                          ? muted
                          : muted?.copyWith(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelText extends StatelessWidget {
  const _ChannelText({
    required this.channels,
    required this.channel,
    required this.distributor,
  });

  final ChannelController channels;
  final Channel? channel;
  final String? distributor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final distributor = this.distributor;
    final connection = channels.connection;
    switch (channel) {
      case Channel.unifiedpush:
        return Text(
          distributor == null
              ? l10n.channelUnifiedPush
              : l10n.channelUnifiedPushThrough(distributor),
        );
      case Channel.connection when channels.background != null:
        return ValueListenableBuilder(
          valueListenable: channels.distributorFailure,
          builder: (context, failure, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.channelConnectionBackground),
              if (failure != null) ...[
                const SizedBox(height: 4),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _failureText(
                      l10n,
                      failure,
                      distributor ?? l10n.distributorGeneric,
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                Text(l10n.distributorRetry),
              ],
            ],
          ),
        );
      case Channel.connection:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.channelConnectionWhileOpen),
            if (connection != null)
              ValueListenableBuilder(
                valueListenable: connection.state,
                builder: (context, state, _) => Text(switch (state) {
                  PushState.connected => l10n.connectionConnected,
                  PushState.connecting => l10n.connectionConnecting,
                  PushState.waiting => l10n.connectionWaiting,
                  PushState.stopped => l10n.connectionStopped,
                }),
              ),
          ],
        );
      case Channel.unknown || null:
        return Text(l10n.channelNone);
    }
  }

  static String _failureText(
    AppLocalizations l10n,
    DistributorFailure failure,
    String name,
  ) => switch (failure) {
    DistributorFailure.unregistered => l10n.distributorFailedUnregistered(name),
    DistributorFailure.network => l10n.distributorFailedNetwork(name),
    DistributorFailure.actionRequired => l10n.distributorFailedAction(name),
    DistributorFailure.vapidRequired => l10n.distributorFailedVapid(name),
    DistributorFailure.internalError => l10n.distributorFailedInternal(name),
    DistributorFailure.noEndpoint => l10n.distributorFailedNoEndpoint(name),
    DistributorFailure.endpointRefused => l10n.distributorFailedEndpoint(name),
  };
}
