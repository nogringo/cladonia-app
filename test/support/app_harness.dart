import 'dart:async';
import 'dart:typed_data';

import 'package:cladonia/accounts/accounts_controller.dart';
import 'package:cladonia/app.dart';
import 'package:cladonia/delivery/android_background.dart';
import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/notifier.dart';
import 'package:cladonia/delivery/unified_push.dart';
import 'package:cladonia/desktop/mac_shell.dart';
import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/history/history_cache.dart';
import 'package:cladonia/history/history_controller.dart';
import 'package:cladonia/history/history_item.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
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

class FakeNotifier implements Notifier {
  final shown = <ShownNotification>[];
  int permissionRequests = 0;

  @override
  Future<void> requestPermission() async => permissionRequests++;

  @override
  Future<void> show(ShownNotification notification) async =>
      shown.add(notification);
}

class MemoryHistoryCache implements HistoryCache {
  List<HistoryItem> items = [];

  @override
  Future<List<HistoryItem>> load() async => items;

  @override
  Future<void> save(List<HistoryItem> items) async => this.items = items;

  @override
  Future<void> clear() async => items = [];
}

class FakeDistributor implements Distributor {
  /// Package names, as [installed] returns them.
  List<String> packages = [];

  /// What [choose] answers.
  bool available = false;

  /// What [current] answers.
  String? inUse;
  int registrations = 0;
  int unregistrations = 0;

  late void Function(String endpoint) endpoint;
  late void Function(Uint8List message) message;
  late void Function() lost;

  @override
  Future<void> listen({
    required void Function(String endpoint) onEndpoint,
    required void Function(Uint8List message) onMessage,
    required void Function() onLost,
  }) async {
    endpoint = onEndpoint;
    message = onMessage;
    lost = onLost;
  }

  @override
  Future<List<String>> installed() async => packages;

  @override
  Future<String?> current() async => inUse;

  @override
  Future<bool> choose() async => available;

  @override
  Future<void> register() async => registrations++;

  @override
  Future<void> unregister() async => unregistrations++;
}

class FakeBackground implements AndroidBackground {
  bool running = false;
  int starts = 0;
  bool optimized = true;
  int allowRequests = 0;

  @override
  Future<void> startConnection() async {
    starts++;
    running = true;
  }

  @override
  Future<void> stopConnection() async => running = false;

  @override
  Future<bool> batteryOptimized() async => optimized;

  @override
  Future<void> allowInBackground() async => allowRequests++;

  /// The names [appName] knows, by package.
  final appNames = <String, String>{};

  @override
  Future<String?> appName(String package) async => appNames[package];
}

/// The whole app on a fake server, with a stream of incoming links. Delivery
/// is not started: its connection has tests of its own.
class AppHarness {
  AppHarness({this.background, this.distributor});

  /// Set for Android.
  final FakeBackground? background;
  final FakeDistributor? distributor;

  final server = FakeServer();
  final secrets = MemorySecretStore();
  final profiles = FakeProfiles();
  final links = StreamController<Uri>();

  late final store = DeviceStore(secrets);
  late final device = DeviceService(
    store,
    client: server.client,
    device: const ThisDevice(platform: DevicePlatform.macos, name: 'Mac'),
  );
  late final accounts = AccountsController(
    device: device,
    store: store,
    profileSource: profiles.at,
  );

  final notifier = FakeNotifier();
  late final delivery = DeliveryController(
    accounts: accounts,
    device: device,
    notifier: notifier,
    l10n: AppLocalizationsEn.new,
    background: background,
    distributor: distributor,
  );

  final cache = MemoryHistoryCache();
  late final history = HistoryController(
    accounts: accounts,
    device: device,
    cache: cache,
  );

  Future<void> start(WidgetTester tester, {LoginItem? loginItem}) async {
    if (!server.handles('GET /api/device/notifications')) {
      server.on(
        'GET /api/device/notifications',
        (_) => json({'notifications': []}),
      );
    }
    await history.start();
    await accounts.load();
    await tester.pumpWidget(
      CladoniaApp(
        accounts: accounts,
        delivery: delivery,
        history: history,
        loginItem: loginItem,
        links: links.stream,
      ),
    );
    await tester.pumpAndSettle();
  }
}
