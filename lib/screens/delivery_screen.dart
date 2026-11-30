import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../delivery/delivery_controller.dart';
import '../delivery/push_connection.dart';
import '../desktop/mac_shell.dart';
import '../l10n/generated/app_localizations.dart';
import '../protocol/api.dart';
import '../protocol/models.dart';
import 'delivery_warnings.dart';
import 'when.dart';

enum _Test { idle, sending, sent, tooSoon, failed }

/// Whether notifications reach this device, and how (app.md, section 4.6).
class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({super.key, required this.delivery, this.loginItem});

  final DeliveryController delivery;

  /// Set on a computer, where notifications arrive only while the app runs.
  final LoginItem? loginItem;

  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  late final AppLifecycleListener _lifecycle;
  String? _distributor;
  _Test _test = _Test.idle;

  /// Null where the system cannot open the app at login.
  bool? _atLogin;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _loadDistributor();
        _loadLoginItem();
      },
    );
    widget.delivery.channel.addListener(_loadDistributor);
    _loadDistributor();
    _loadLoginItem();
  }

  /// Also after a visit to System Settings, where it can change.
  void _loadLoginItem() => unawaited(() async {
    final enabled = await widget.loginItem?.enabled();
    if (mounted) setState(() => _atLogin = enabled);
  }());

  Future<void> _setLoginItem(bool enabled) async {
    final loginItem = widget.loginItem;
    if (loginItem == null) return;
    setState(() => _atLogin = enabled);
    final now = await loginItem.setEnabled(enabled);
    if (mounted) setState(() => _atLogin = now);
  }

  @override
  void dispose() {
    widget.delivery.channel.removeListener(_loadDistributor);
    _lifecycle.dispose();
    super.dispose();
  }

  void _loadDistributor() => unawaited(() async {
    final name = await widget.delivery.distributorName();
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
          DeliveryWarnings(delivery: delivery, distributor: true),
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
            valueListenable: delivery.channel,
            builder: (context, channel, _) => ListTile(
              leading: const Icon(Icons.swap_vert),
              title: Text(l10n.channelTitle),
              subtitle: _ChannelText(
                delivery: delivery,
                channel: channel,
                distributor: _distributor,
              ),
            ),
          ),
          if (_atLogin case final atLogin?)
            SwitchListTile(
              secondary: const Icon(Icons.power_settings_new),
              title: Text(l10n.openAtLogin),
              subtitle: Text(l10n.openAtLoginNote),
              value: atLogin,
              onChanged: (value) => unawaited(_setLoginItem(value)),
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
    required this.delivery,
    required this.channel,
    required this.distributor,
  });

  final DeliveryController delivery;
  final Channel? channel;
  final String? distributor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final distributor = this.distributor;
    final connection = delivery.connection;
    switch (channel) {
      case Channel.unifiedpush:
        return Text(
          distributor == null
              ? l10n.channelUnifiedPush
              : l10n.channelUnifiedPushThrough(distributor),
        );
      case Channel.connection when delivery.background != null:
        return Text(l10n.channelConnectionBackground);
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
}
