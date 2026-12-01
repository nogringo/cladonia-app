import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/push_connection.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/base64url.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _fixture = jsonDecode(
  File('test/fixtures/server_payloads.json').readAsStringSync(),
) as Map<String, dynamic>;

Uint8List _message(String name) =>
    decodeBase64Url(_fixture['payloads'][name]['message'] as String);

final _alice = 'ab' * 32;
final _bob = 'bc' * 32;

void main() {
  late AppHarness app;
  late DeliveryController delivery;
  final opened = <Pairing>[];
  late void Function(Uint8List) receive;
  late void Function() drop;

  PushConnection connect(
    Pairing pairing, {
    required void Function(Uint8List) onMessage,
    required void Function() onDropped,
  }) {
    opened.add(pairing);
    receive = onMessage;
    drop = onDropped;
    return PushConnection(
      url: Uri.parse('ws://unused'),
      credential: pairing.credential,
      onMessage: onMessage,
      connect: (_, _) => Completer<WebSocket>().future,
    );
  }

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
      device: app.device,
      notifier: app.notifier,
      l10n: AppLocalizationsEn.new,
      connectionFor: connect,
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
    await delivery.start();
    await pumpEventQueue();
    expect(opened, isEmpty);
    expect(app.notifier.permissionRequests, 0);
  });

  test('a paired device connects and asks to show notifications', () async {
    await paired();
    await delivery.start();
    await pumpEventQueue();
    expect(opened.single.credential, 'secret');
    expect(app.notifier.permissionRequests, 1);
  });

  test('a payload from the server shows as a notification', () async {
    await paired();
    await delivery.start();
    await pumpEventQueue();

    receive(_message('reply'));
    await pumpEventQueue();

    final shown = app.notifier.shown.single;
    expect(shown.text.title, 'Alice replied');
    expect(shown.text.body, 'Héllo 👋 from the other side');
    expect(shown.text.subtitle, contains('Alice'));
    expect(shown.payload.link, 'nostr:nevent1example');
    expect(shown.group, _alice);
    expect(shown.mutes, [MuteKind.account, MuteKind.thread]);
  });

  test(
    'a gift wrap shows with no sender, no link and nothing to mute',
    () async {
      await paired();
      await delivery.start();
      await pumpEventQueue();

      receive(_message('dm'));
      await pumpEventQueue();

      expect(app.notifier.shown.single.text.title, 'New private message');
      expect(app.notifier.shown.single.payload.link, isNull);
      expect(app.notifier.shown.single.mutes, isEmpty);
    },
  );

  test(
    'a private message shows as the device read it, or not at all',
    () async {
      await paired();
      final opener = FakeOpener();
      final listed = <Payload>[];
      final reading = DeliveryController(
        accounts: app.accounts,
        device: app.device,
        notifier: app.notifier,
        l10n: AppLocalizationsEn.new,
        connectionFor: connect,
        messages: opener,
        onReceived: listed.add,
      );
      addTearDown(reading.stop);
      await reading.start();
      await pumpEventQueue();

      opener.answer = (payload) => payload.copyWith(
        author: _bob,
        name: 'Bob',
        content: 'Lunch?',
        participants: [_alice, _bob],
      );
      receive(_message('dm'));
      await pumpEventQueue();
      expect(app.notifier.shown.single.text.title, 'Private message from Bob');
      expect(app.notifier.shown.single.text.body, 'Lunch?');
      expect(app.notifier.shown.single.mutes, isEmpty);
      // The list takes it decrypted, so it is not decrypted again.
      expect(listed.single.content, 'Lunch?');

      // A copy of a message sent from this key, or an old one.
      opener.answer = (_) => null;
      receive(_message('dm'));
      await pumpEventQueue();
      expect(app.notifier.shown, hasLength(1));
      expect(listed, hasLength(1));
      expect(reading.lastArrival.value, isNotNull);
    },
  );

  test('each arrival is kept as the last one, across launches', () async {
    await paired();
    await delivery.start();
    await pumpEventQueue();
    expect(delivery.lastArrival.value, isNull);

    final before = DateTime.now();
    receive(_message('dm'));
    await pumpEventQueue();

    final arrival = delivery.lastArrival.value!;
    expect(arrival.isBefore(before), isFalse);
    expect(
      (await app.store.lastArrival())!.millisecondsSinceEpoch,
      arrival.millisecondsSinceEpoch,
    );
  });

  test('what another engine received reaches the window', () async {
    final received = <Payload>[];
    delivery = DeliveryController(
      accounts: app.accounts,
      device: app.device,
      notifier: app.notifier,
      l10n: AppLocalizationsEn.new,
      connectionFor: connect,
      onReceived: received.add,
    );
    await paired();
    await delivery.start();
    final at = DateTime(2026, 11, 30, 19, 43);
    await app.store.saveLastArrival(at);

    final test = Payload(
      version: 1,
      keys: [_alice],
      type: PayloadType.test,
      at: DateTime.utc(2026, 11, 30),
    );
    await delivery.forwarded(test);

    expect(delivery.lastArrival.value, at);
    expect(received, [test]);
  });

  test('what cannot be decrypted is dropped', () async {
    await paired();
    await delivery.start();
    await pumpEventQueue();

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
    await delivery.start();
    await pumpEventQueue();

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

  group('on Android', () {
    const endpoint = 'https://ntfy.example/upAbc';
    late FakeDistributor distributor;
    late FakeBackground background;

    setUp(() {
      distributor = FakeDistributor();
      background = FakeBackground();
      delivery = DeliveryController(
        accounts: app.accounts,
        device: app.device,
        notifier: app.notifier,
        l10n: AppLocalizationsEn.new,
        connectionFor: connect,
        distributor: distributor,
        background: background,
        endpointWait: const Duration(milliseconds: 20),
      );
      app.server.on('PUT /api/device', (_) => empty());
    });

    List<Map<String, Object?>> registrations() => [
      for (final request in app.server.requests)
        if (request.method == 'PUT' && request.url.path == '/api/device')
          app.server.bodyOf(request),
    ];

    Future<void> withEndpoint() async {
      distributor
        ..packages = ['io.heckel.ntfy']
        ..available = true;
      await paired();
      await delivery.start();
      await pumpEventQueue();
      distributor.endpoint(endpoint);
      await pumpEventQueue();
    }

    test('the last channel and its risks are known once started', () async {
      await paired();
      await delivery.start();

      expect(delivery.channel.value, Channel.connection);
      expect(delivery.risks.value, (
        batteryOptimized: true,
        noDistributor: true,
      ));
    });

    test('without a distributor, the service keeps the connection', () async {
      await paired();
      await delivery.start();
      await pumpEventQueue();

      expect(background.running, isTrue);
      expect(opened, isEmpty, reason: 'the service connects, not the app');
      expect(delivery.channel.value, Channel.connection);
      expect(registrations(), isEmpty, reason: 'the server knows it already');
    });

    test('an endpoint from the distributor replaces the connection', () async {
      background.running = true;
      await withEndpoint();

      expect(distributor.registrations, 1);
      expect(registrations().single['channel'], 'unifiedpush');
      expect(registrations().single['endpoint'], endpoint);
      expect(delivery.channel.value, Channel.unifiedpush);
      expect(background.running, isFalse);
      expect(opened, isEmpty);
    });

    test('a change of language reaches the running service', () async {
      await paired();
      await delivery.start();
      await pumpEventQueue();
      final starts = background.starts;

      await delivery.languageChanged();

      expect(background.starts, starts + 1);
      expect(app.notifier.relabels, 1);
    });

    test('a change of language starts no service on UnifiedPush', () async {
      await withEndpoint();

      await delivery.languageChanged();

      expect(background.running, isFalse);
      expect(app.notifier.relabels, 1);
    });

    test('the distributor in use shows by its name', () async {
      distributor.inUse = 'io.heckel.ntfy';
      expect(await delivery.distributorName(), 'io.heckel.ntfy');
      background.appNames['io.heckel.ntfy'] = 'ntfy';
      expect(await delivery.distributorName(), 'ntfy');
      expect(await delivery.hasDistributor(), isFalse);
      distributor.packages = ['io.heckel.ntfy'];
      expect(await delivery.hasDistributor(), isTrue);
    });

    test('what the distributor delivers shows as a notification', () async {
      await withEndpoint();

      distributor.message(_message('reply'));
      await pumpEventQueue();

      expect(app.notifier.shown.single.text.title, 'Alice replied');
    });

    test('an endpoint the server refuses leaves the connection', () async {
      app.server.on(
        'PUT /api/device',
        (_) => json({
          'error': 'the endpoint must be a public HTTPS URL',
        }, status: 400),
      );
      await withEndpoint();

      expect(background.running, isTrue);
      expect(delivery.channel.value, Channel.connection);
      expect(await app.device.reception(), Reception.connection);
    });

    test(
      'a distributor that gives no endpoint leaves the connection',
      () async {
        distributor
          ..packages = ['io.heckel.ntfy']
          ..available = true;
        await paired();
        await delivery.start();
        await pumpEventQueue();
        expect(background.running, isFalse);

        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(background.running, isTrue);
      },
    );

    test('an endpoint kept from the last launch is used at once', () async {
      await withEndpoint();
      await delivery.stop();
      final next = DeliveryController(
        accounts: app.accounts,
        device: app.device,
        notifier: app.notifier,
        l10n: AppLocalizationsEn.new,
        connectionFor: connect,
        distributor: distributor,
        background: background,
        endpointWait: const Duration(milliseconds: 20),
      );
      addTearDown(next.stop);

      await next.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(next.channel.value, Channel.unifiedpush);
      expect(background.running, isFalse);
      expect(distributor.registrations, 2, reason: 'registered at each start');
    });

    test('a lost distributor hands over to the connection', () async {
      await withEndpoint();

      distributor.lost();
      await pumpEventQueue();

      expect(background.running, isTrue);
      expect(registrations().last['channel'], 'connection');
      expect(registrations().last.containsKey('endpoint'), isFalse);
    });

    test('a distributor installed later replaces the connection', () async {
      await paired();
      await delivery.start();
      await pumpEventQueue();
      expect(distributor.registrations, 0);

      distributor
        ..packages = ['io.heckel.ntfy']
        ..available = true;
      await delivery.resumed();
      distributor.endpoint(endpoint);
      await pumpEventQueue();

      expect(distributor.registrations, 1);
      expect(background.running, isFalse);
    });

    test('removing the last key unregisters from the distributor', () async {
      await withEndpoint();
      app.server.on('DELETE /api/device/keys/$_alice', (_) => empty());

      await app.accounts.remove(_alice);
      await pumpEventQueue();

      expect(distributor.unregistrations, 1);
      expect(delivery.channel.value, isNull);
      expect(await app.device.reception(), Reception.connection);
    });

    test(
      'while the app is closed, UnifiedPush only shows and registers',
      () async {
        await paired();
        await delivery.listen();

        distributor.message(_message('reply'));
        distributor.endpoint(endpoint);
        await pumpEventQueue();
        distributor.lost();
        await pumpEventQueue();

        expect(app.notifier.shown.single.text.title, 'Alice replied');
        expect(registrations().single['endpoint'], endpoint);
        expect(background.starts, 0);
        expect(opened, isEmpty);
      },
    );
  });

  group('after a time without a connection', () {
    final mark = DateTime.utc(2025, 11, 30, 10);
    late List<Payload> received;

    setUp(() {
      received = [];
      delivery = DeliveryController(
        accounts: app.accounts,
        device: app.device,
        notifier: app.notifier,
        l10n: AppLocalizationsEn.new,
        connectionFor: connect,
        catchUpDelay: Duration.zero,
        onReceived: received.add,
      );
    });

    Map<String, Object?> row(int id, String event, Duration after) {
      final at = mark.add(after).millisecondsSinceEpoch ~/ 1000;
      return {
        'id': id,
        'created_at': at,
        'body': {
          'v': 1,
          'keys': [_alice],
          'type': 'mention',
          'at': at,
          'id': event * 32,
          'name': 'Bob',
        },
      };
    }

    void history(List<Map<String, Object?>> rows) => app.server.on(
      'GET /api/device/notifications',
      (_) => json({'notifications': rows}),
    );

    Future<void> connected() async {
      await delivery.start();
      await pumpEventQueue();
      delivery.connection!.state.value = PushState.connected;
      await pumpEventQueue();
    }

    test('what was missed shows as one notification', () async {
      await paired();
      await app.store.saveHistoryUpTo(mark);
      history([
        row(13, '0c', const Duration(minutes: 3)),
        row(12, '0b', const Duration(minutes: 2)),
        row(11, '0a', const Duration(minutes: -1)),
      ]);

      await connected();

      final shown = app.notifier.shown.single;
      expect(shown.text.title, '2 new notifications');
      expect(shown.text.subtitle, 'Alice');
      expect(received, hasLength(2));
      expect(
        await app.store.historyUpTo(),
        mark.add(const Duration(minutes: 3)),
      );
    });

    test('a single missed notification shows as itself', () async {
      await paired();
      await app.store.saveHistoryUpTo(mark);
      history([row(12, '0b', const Duration(minutes: 2))]);

      await connected();

      expect(app.notifier.shown.single.text.title, 'Bob mentioned you');
    });

    test('what came through the connection is not counted again', () async {
      await paired();
      await connected();
      receive(_message('reply'));
      await pumpEventQueue();
      // As if the push came while the history was being read.
      await app.store.saveHistoryUpTo(mark);
      history([
        row(13, '0b', const Duration(hours: 1)),
        {...row(12, '01', const Duration(minutes: 53))},
      ]);

      delivery.connection!.state.value = PushState.waiting;
      delivery.connection!.state.value = PushState.connected;
      await pumpEventQueue();

      expect(app.notifier.shown.map((n) => n.text.title), [
        'Alice replied',
        'Bob mentioned you',
      ]);
    });

    test('without a mark, nothing counts as missed', () async {
      await paired();
      history([row(12, '0b', const Duration(minutes: 2))]);

      await connected();

      expect(app.notifier.shown, isEmpty);
      expect(
        await app.store.historyUpTo(),
        mark.add(const Duration(minutes: 2)),
      );
    });

    test('each push moves the mark', () async {
      await paired();
      await app.store.saveHistoryUpTo(mark);
      history([]);
      await connected();

      receive(_message('reply'));
      await pumpEventQueue();

      expect(
        await app.store.historyUpTo(),
        DateTime.fromMillisecondsSinceEpoch(1764500000 * 1000, isUtc: true),
      );
      expect(received.single.id, '01' * 32);
    });
  });
}
