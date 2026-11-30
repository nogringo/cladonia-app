import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/push_connection.dart';
import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/base64url.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _fixture = jsonDecode(
  File('test/fixtures/server_payloads.json').readAsStringSync(),
) as Map<String, dynamic>;

Uint8List _message(String name) =>
    decodeBase64Url(_fixture['payloads'][name]['message'] as String);

final _alice = 'ab' * 32;

void main() {
  late AppHarness app;
  late DeliveryController delivery;
  final opened = <Pairing>[];
  late void Function(Uint8List) receive;
  late void Function() drop;

  setUp(() async {
    opened.clear();
    app = AppHarness();
    // The payloads of the fixture are encrypted for these keys.
    app.secrets.values['device_keys'] = jsonEncode({
      'private_key': _fixture['device_private'],
      'auth_secret': _fixture['auth_secret'],
    });
    delivery = DeliveryController(
      accounts: app.accounts,
      device: DeviceService(app.store, client: app.server.client),
      notifier: app.notifier,
      l10n: AppLocalizationsEn.new,
      connectionFor: (pairing, {required onMessage, required onDropped}) {
        opened.add(pairing);
        receive = onMessage;
        drop = onDropped;
        return PushConnection(
          url: Uri.parse('ws://unused'),
          credential: pairing.credential,
          onMessage: onMessage,
          connect: (_, _) => Completer<WebSocket>().future,
        );
      },
    );
  });

  tearDown(() => delivery.stop());

  Future<void> paired() async {
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    await app.store.saveProfiles({_alice: const Profile(name: 'Alice')});
    await app.accounts.load();
    // The check with the server that loading starts.
    await pumpEventQueue();
  }

  test('nothing connects while no key is paired', () async {
    await app.accounts.load();
    delivery.start();
    expect(opened, isEmpty);
    expect(app.notifier.permissionRequests, 0);
  });

  test('a paired device connects and asks to show notifications', () async {
    await paired();
    delivery.start();
    expect(opened.single.credential, 'secret');
    expect(app.notifier.permissionRequests, 1);
  });

  test('a payload from the server shows as a notification', () async {
    await paired();
    delivery.start();

    receive(_message('reply'));
    await pumpEventQueue();

    final shown = app.notifier.shown.single;
    expect(shown.text.title, 'Alice replied');
    expect(shown.text.body, 'Héllo 👋 from the other side');
    expect(shown.text.subtitle, contains('Alice'));
    expect(shown.link, 'nostr:nevent1example');
    expect(shown.group, _alice);
  });

  test('a gift wrap shows with no sender and no link', () async {
    await paired();
    delivery.start();

    receive(_message('dm'));
    await pumpEventQueue();

    expect(app.notifier.shown.single.text.title, 'New private message');
    expect(app.notifier.shown.single.link, isNull);
  });

  test('what cannot be decrypted is dropped', () async {
    await paired();
    delivery.start();

    receive(Uint8List(100));
    await pumpEventQueue();

    expect(app.notifier.shown, isEmpty);
  });

  test('a drop checks whether the server still knows the device', () async {
    await paired();
    app.server.on(
      'GET /api/device',
      (_) => json({'error': 'unknown device credential'}, status: 401),
    );
    delivery.start();

    drop();
    await pumpEventQueue();

    expect(app.accounts.pairing, isNull);
    expect(delivery.connection, isNull);
  });

  test('a test notification is asked of the server', () async {
    await paired();
    app.server.on(
      'POST /api/device/test',
      (_) => json({'error': 'one test notification per minute'}, status: 429),
    );

    await expectLater(
      delivery.sendTest(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 429)),
    );
    expect(app.server.requests.last.headers['authorization'], 'Bearer secret');
  });
}
