// Posts demo notifications through the app's own delivery code, for the
// Zapstore screenshot of the notification shade. It needs no server, and
// replaces the app on the device: use an emulator kept for screenshots.
// See tool/notifications_screenshot.sh.
import 'package:dostr_core/dostr_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import 'package:cladonia/accounts/accounts_controller.dart';
import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/notification_actions.dart';
import 'package:cladonia/delivery/notifier.dart';
import 'package:cladonia/delivery/pictures.dart';
import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/stores.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/login/signers.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/profiles/profile_source.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:cladonia/settings/language_setting.dart';

final _lena = 'a1' * 32;
final _maps = 'b2' * 32;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = DeviceStore(secrets: _MemoryStore(), data: _MemoryStore());
  await store.savePairing(
    Pairing(
      origin: Uri.parse('https://cladonia.net'),
      deviceId: 7,
      credential: 'demo',
      keys: [_lena, _maps],
    ),
  );
  await store.saveProfiles({
    _lena: const Profile(name: 'Lena'),
    _maps: const Profile(name: 'Ridgeline Maps'),
  });
  final device = DeviceService(
    store,
    client: http.Client(),
    device: const ThisDevice(platform: DevicePlatform.android, name: 'Pixel'),
  );
  final language = LanguageSetting(device);
  await language.load();
  final relays = RelayManager(
    nostrTransportFactory: webSocketTransportFactory(),
  );
  final accounts = AccountsController(
    device: device,
    store: store,
    profileSource: (_) => OutboxProfileSource(relays, const []),
    signers: Signers(relays),
  );
  await accounts.load(refresh: false);
  final notifier = SystemNotifier(language.texts);
  await notifier.initialize(
    onChoice: (_) {},
    inBackground: notificationActionInBackground,
  );
  final delivery = DeliveryController(
    accounts: accounts,
    device: device,
    notifier: notifier,
    l10n: language.texts,
    interactive: false,
    pictures: NetworkPictures(http.Client()),
  );
  runApp(const SizedBox());
  // A notification updated in place keeps its time and may leave its group.
  await FlutterLocalNotificationsPlugin().cancelAll();
  for (final payload in _demo(DateTime.now().toUtc())) {
    await delivery.show(payload);
  }
  debugPrint('Demo notifications posted');
}

/// Oldest first, so that the newest shows on top.
List<Payload> _demo(DateTime now) {
  var id = 0;
  Payload event(
    String key,
    PayloadType type, {
    required int minutesAgo,
    required String name,
    required String color,
    String? thread,
    String? content,
    int? sats,
  }) {
    id++;
    return Payload(
      version: 1,
      keys: [key],
      type: type,
      at: now.subtract(Duration(minutes: minutesAgo)),
      id: id.toRadixString(16).padLeft(64, '0'),
      thread: thread,
      author: name.hashCode.toRadixString(16).padLeft(64, '0'),
      name: name,
      picture:
          'https://api.dicebear.com/9.x/notionists/png'
          '?seed=$name&size=256&backgroundColor=$color',
      content: content,
      amountMsat: sats == null ? null : sats * 1000,
      link: 'nostr:nevent1demo',
    );
  }

  final writeUp = 'f1' * 32;
  return [
    event(
      _maps,
      PayloadType.reply,
      minutesAgo: 50,
      name: 'Ana',
      color: 'f3dcc6',
      thread: 'f4' * 32,
      content: 'Do you ship the paper edition to Portugal?',
    ),
    event(
      _maps,
      PayloadType.mention,
      minutesAgo: 30,
      name: 'Theo',
      color: 'd9e4f5',
      thread: 'f3' * 32,
      content: 'Heading up the ridge on Saturday with the new map. Who is in?',
    ),
    Payload(
      version: 1,
      keys: [_lena],
      type: PayloadType.dm,
      at: now.subtract(const Duration(minutes: 20)),
      id: 'd1' * 32,
    ),
    event(
      _lena,
      PayloadType.zap,
      minutesAgo: 12,
      name: 'Maya',
      color: 'e6d5ef',
      thread: 'f2' * 32,
      sats: 2100,
      content: 'Thanks for the trail map!',
    ),
    event(
      _lena,
      PayloadType.reply,
      minutesAgo: 5,
      name: 'Sam',
      color: 'f6e7b4',
      thread: writeUp,
      content: 'Saving this one for the weekend.',
    ),
    event(
      _lena,
      PayloadType.reply,
      minutesAgo: 2,
      name: 'Jonas',
      color: 'c0d6b8',
      thread: writeUp,
      content:
          'Great write-up. The part about relays finally made it click for me.',
    ),
  ];
}

class _MemoryStore implements KeyValueStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}
