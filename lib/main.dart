import 'dart:async';

import 'package:dostr_core/dostr_core.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'app.dart';
import 'delivery/delivery_controller.dart';
import 'delivery/notifier.dart';
import 'device/device_service.dart';
import 'device/device_store.dart';
import 'device/this_device.dart';
import 'l10n/system_locale.dart';
import 'profiles/profile_source.dart';
import 'protocol/server.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = DeviceStore(KeychainStore());
  final device = DeviceService(store, client: http.Client());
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
    thisDevice: await ThisDevice.describe(),
  );
  final notifier = SystemNotifier(
    channelName: systemLocalizations().notificationChannel,
  );
  await notifier.initialize(onTap: (link) => unawaited(openEventLink(link)));
  final delivery = DeliveryController(
    accounts: accounts,
    device: device,
    notifier: notifier,
    l10n: systemLocalizations,
  )..start();
  unawaited(accounts.load());
  runApp(CladoniaApp(accounts: accounts, delivery: delivery));
}
