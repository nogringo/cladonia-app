import 'dart:async';

import 'package:dostr_core/dostr_core.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'accounts/accounts_controller.dart';
import 'app.dart';
import 'device/device_service.dart';
import 'device/device_store.dart';
import 'device/this_device.dart';
import 'profiles/profile_source.dart';
import 'protocol/server.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = DeviceStore(KeychainStore());
  final relays = RelayManager(
    nostrTransportFactory: webSocketTransportFactory(),
  );
  final accounts = AccountsController(
    device: DeviceService(store, client: http.Client()),
    store: store,
    profileSource: (origin) => RelayProfileSource(relays, [
      ServerAddresses.of(origin).relay.toString(),
      ...profileRelays,
    ]),
    thisDevice: await ThisDevice.describe(),
  );
  unawaited(accounts.load());
  runApp(CladoniaApp(accounts: accounts));
}
