import 'dart:async';

import 'package:cladonia/accounts/accounts_controller.dart';
import 'package:cladonia/app.dart';
import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/profiles/profile_source.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

class FakeProfiles implements ProfileSource {
  final profiles = <String, Profile>{};
  final asked = <Uri>[];

  Uri? _origin;

  ProfileSource at(Uri origin) {
    _origin = origin;
    return this;
  }

  @override
  Future<Map<String, Profile>> fetch(List<String> pubkeys) async {
    asked.add(_origin!);
    return {for (final key in pubkeys) key: ?profiles[key]};
  }
}

/// The whole app on a fake server, with a stream of incoming links.
class AppHarness {
  final server = FakeServer();
  final secrets = MemorySecretStore();
  final profiles = FakeProfiles();
  final links = StreamController<Uri>();

  late final store = DeviceStore(secrets);
  late final accounts = AccountsController(
    device: DeviceService(store, client: server.client),
    store: store,
    profileSource: profiles.at,
    thisDevice: const ThisDevice(platform: DevicePlatform.macos, name: 'Mac'),
  );

  Future<void> start(WidgetTester tester) async {
    await accounts.load();
    await tester.pumpWidget(
      CladoniaApp(accounts: accounts, links: links.stream),
    );
    await tester.pumpAndSettle();
  }
}
