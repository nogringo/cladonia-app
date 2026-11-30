import 'dart:async';
import 'dart:ui';

import 'package:dostr_core/dostr_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'app.dart';
import 'delivery/android_background.dart';
import 'delivery/delivery_controller.dart';
import 'delivery/notifier.dart';
import 'delivery/unified_push.dart';
import 'device/device_service.dart';
import 'device/device_store.dart';
import 'device/this_device.dart';
import 'l10n/system_locale.dart';
import 'profiles/profile_source.dart';
import 'protocol/server.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final android = defaultTargetPlatform == TargetPlatform.android;
  // UnifiedPush starts the app this way to deliver a message while it is
  // closed: no window, and no request but what the message needs.
  final background = args.contains('--unifiedpush-bg');
  final parts = await _Parts.create(
    onTap: background ? (_) {} : (link) => unawaited(openEventLink(link)),
  );
  final delivery = parts.delivery(
    distributor: android ? UnifiedPushDistributor() : null,
    background: android ? AndroidBackgroundChannel(systemLocalizations) : null,
    interactive: !background,
  );
  if (background) {
    await parts.accounts.load(refresh: false);
    await delivery.listen();
    return;
  }
  await delivery.start();
  unawaited(parts.accounts.load());
  runApp(CladoniaApp(accounts: parts.accounts, delivery: delivery));
}

/// The engine of the Android foreground service that keeps the connection
/// while no UnifiedPush distributor is installed.
@pragma('vm:entry-point')
Future<void> connectionMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final parts = await _Parts.create(onTap: (_) {});
  final accounts = parts.accounts;
  final service = ConnectionServiceChannel()
    ..listen(onReload: () => accounts.load(refresh: false));
  accounts.addListener(() {
    if (accounts.loaded && accounts.pairing == null) unawaited(service.stop());
  });
  await parts.delivery(interactive: false).start();
  await accounts.load();
}

class _Parts {
  _Parts(this.device, this.accounts, this.notifier);

  static Future<_Parts> create({
    required void Function(String? link) onTap,
  }) async {
    final store = DeviceStore(KeychainStore());
    final device = DeviceService(
      store,
      client: http.Client(),
      device: await ThisDevice.describe(),
    );
    final relays = RelayManager(
      nostrTransportFactory: webSocketTransportFactory(),
    );
    final accounts = AccountsController(
      device: device,
      store: store,
      profileSource: (origin) => RelayProfileSource(relays, [
        ServerAddresses.of(origin).relay.toString(),
        ...profileRelays,
      ]),
    );
    final notifier = SystemNotifier(
      channelName: systemLocalizations().notificationChannel,
    );
    await notifier.initialize(onTap: onTap);
    return _Parts(device, accounts, notifier);
  }

  final DeviceService device;
  final AccountsController accounts;
  final SystemNotifier notifier;

  DeliveryController delivery({
    Distributor? distributor,
    AndroidBackground? background,
    required bool interactive,
  }) => DeliveryController(
    accounts: accounts,
    device: device,
    notifier: notifier,
    l10n: systemLocalizations,
    distributor: distributor,
    background: background,
    interactive: interactive,
  );
}
