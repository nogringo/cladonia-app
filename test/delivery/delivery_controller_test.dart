import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cladonia/delivery/conversations.dart';
import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/notifier.dart';
import 'package:cladonia/delivery/seen.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/messages/direct_messages.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/base64url.dart';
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
  late List<Payload> received;
  late List<Seen> seen;

  DeliveryController deliveryWith({MessageOpener? messages}) =>
      DeliveryController(
        accounts: app.accounts,
        device: app.device,
        notifier: app.notifier,
        l10n: AppLocalizationsEn.new,
        messages: messages,
        onReceived: received.add,
        onSeen: seen.add,
      );

  setUp(() {
    received = [];
    seen = [];
    app = AppHarness();
    // The payloads of the fixture are encrypted for these keys.
    app.secrets.values['device_keys'] = jsonEncode({
      'private_key': _fixture['device_private'],
      'auth_secret': _fixture['auth_secret'],
    });
    delivery = deliveryWith();
  });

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

  test('a payload from the server shows as a notification', () async {
    await paired();

    await delivery.received(_message('reply'));

    final shown = app.notifier.shown.single;
    expect(shown.text.title, 'Alice replied');
    expect(shown.text.body, 'Héllo 👋 from the other side');
    expect(shown.text.subtitle, contains('Alice'));
    expect(shown.payload.link, 'nostr:nevent1example');
    expect(shown.group, _alice);
    expect(shown.actions, [
      NotificationAction.muteAccount,
      NotificationAction.muteThread,
    ]);
  });

  test('a reply offers to report it when its key is logged in', () async {
    await paired();
    await app.store.saveLogins({
      _alice: StoredLogin(
        PrivateKeyLogin(pubkey: _alice, privateKey: 'cd' * 32),
      ),
    });

    await delivery.received(_message('reply'));

    expect(app.notifier.shown.single.actions, [
      NotificationAction.muteAccount,
      NotificationAction.muteThread,
      NotificationAction.reportSpam,
    ]);
  });

  test(
    'a gift wrap shows with no sender, no link and nothing to mute',
    () async {
      await paired();

      await delivery.received(_message('dm'));

      expect(app.notifier.shown.single.text.title, 'New private message');
      expect(app.notifier.shown.single.payload.link, isNull);
      expect(app.notifier.shown.single.actions, isEmpty);
    },
  );

  test(
    'a private message shows as the device read it, or not at all',
    () async {
      await paired();
      final opener = FakeOpener();
      delivery = deliveryWith(messages: opener);

      opener.answer = (payload) => payload.copyWith(
        author: _bob,
        name: 'Bob',
        content: 'Lunch?',
        participants: [_alice, _bob],
        wrapped: true,
      );
      await delivery.received(_message('dm'));
      expect(app.notifier.shown.single.text.title, 'Private message from Bob');
      expect(app.notifier.shown.single.text.body, 'Lunch?');
      expect(app.notifier.shown.single.actions, [
        NotificationAction.muteAccount,
        NotificationAction.delete,
      ]);
      // The list takes it decrypted, so it is not decrypted again.
      expect(received.single.content, 'Lunch?');

      // A copy of a message sent from this key, or an old one.
      opener.answer = (_) => null;
      await delivery.received(_message('dm'));
      expect(app.notifier.shown, hasLength(1));
      expect(received, hasLength(1));
      expect(delivery.lastArrival.value, isNotNull);
    },
  );

  test('a kind 4 offers to report it, not to delete it', () async {
    await paired();
    await app.store.saveLogins({
      _alice: StoredLogin(
        PrivateKeyLogin(pubkey: _alice, privateKey: 'cd' * 32),
      ),
    });
    final opener = FakeOpener();
    delivery = deliveryWith(messages: opener);

    opener.answer = (payload) => payload.copyWith(
      author: _bob,
      name: 'Bob',
      content: 'Win 100,000 euros',
      participants: [_alice, _bob],
      legacy: true,
    );
    await delivery.received(_message('dm'));

    expect(app.notifier.shown.single.actions, [
      NotificationAction.muteAccount,
      NotificationAction.reportSpam,
    ]);
  });

  test('each arrival is kept as the last one, across launches', () async {
    await paired();
    await delivery.loadArrival();
    expect(delivery.lastArrival.value, isNull);

    final before = DateTime.now();
    await delivery.received(_message('dm'));

    final arrival = delivery.lastArrival.value!;
    expect(arrival.isBefore(before), isFalse);
    expect(
      (await app.store.lastArrival())!.millisecondsSinceEpoch,
      arrival.millisecondsSinceEpoch,
    );
  });

  test('what another engine received reaches the window', () async {
    await paired();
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

    await delivery.received(Uint8List(100));

    expect(app.notifier.shown, isEmpty);
    expect(delivery.lastArrival.value, isNull);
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

  group('seen on another device', () {
    final reply = Payload.decode(
      utf8.encode(_fixture['payloads']['reply']['json'] as String),
    );
    final dm = Payload.decode(
      utf8.encode(_fixture['payloads']['dm']['json'] as String),
    );
    int idOf(Payload payload) => notificationIdOf(conversationOf(payload));

    test('the events it names leave the screen, and show nothing', () async {
      await paired();
      await delivery.received(_message('reply'));
      await delivery.received(_message('dm'));
      final arrival = delivery.lastArrival.value;

      await delivery.received(_message('seen_ids'));

      expect(app.notifier.cancelled, [idOf(reply)]);
      expect(app.notifier.screen, {idOf(dm)});
      expect(app.notifier.shown, hasLength(2));
      expect(received, hasLength(2));
      expect(seen.single.ids, {'01' * 32});
      expect(delivery.lastArrival.value, arrival);
      // The thread starts again with its next event.
      expect(await app.store.conversations(), hasLength(1));
    });

    test('everything up to a time leaves the screen', () async {
      await paired();
      await delivery.received(_message('reply'));
      await delivery.received(_message('dm'));
      final later = Payload(
        version: 1,
        keys: [_alice],
        type: PayloadType.mention,
        at: dm.at.add(const Duration(seconds: 1)),
        id: '09' * 32,
      );
      await delivery.show(later);

      await delivery.received(_message('seen_up_to'));

      expect(app.notifier.screen, {idOf(later)});
    });

    test('a thread with an event not seen yet stays whole', () async {
      await paired();
      await delivery.received(_message('reply'));
      await delivery.show(
        Payload(
          version: 1,
          keys: [_alice],
          type: PayloadType.reply,
          at: reply.at.add(const Duration(minutes: 1)),
          id: '09' * 32,
          thread: reply.thread,
        ),
      );

      await delivery.received(_message('seen_ids'));

      expect(app.notifier.cancelled, isEmpty);
      expect(app.notifier.shown.last.text.title, '2 notifications in a thread');
    });

    test('what another account saw leaves this one alone', () async {
      await paired();
      await delivery.show(
        Payload(
          version: 1,
          keys: [_bob],
          type: PayloadType.mention,
          at: reply.at,
          id: '01' * 32,
        ),
      );

      await delivery.received(_message('seen_ids'));
      await delivery.received(_message('seen_up_to'));

      expect(app.notifier.cancelled, isEmpty);
    });
  });

  group('after a time without a connection', () {
    final mark = DateTime.utc(2025, 11, 30, 10);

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

    test('what was missed shows as one notification', () async {
      await paired();
      await app.store.saveHistoryUpTo(mark);
      history([
        row(13, '0c', const Duration(minutes: 3)),
        row(12, '0b', const Duration(minutes: 2)),
        row(11, '0a', const Duration(minutes: -1)),
      ]);

      await delivery.catchUp();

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

      await delivery.catchUp();

      expect(app.notifier.shown.single.text.title, 'Bob mentioned you');
    });

    test('what came through the connection is not counted again', () async {
      await paired();
      await delivery.received(_message('reply'));
      // As if the push came while the history was being read.
      await app.store.saveHistoryUpTo(mark);
      history([
        row(13, '0b', const Duration(hours: 1)),
        {...row(12, '01', const Duration(minutes: 53))},
      ]);

      await delivery.catchUp();

      expect(app.notifier.shown.map((n) => n.text.title), [
        'Alice replied',
        'Bob mentioned you',
      ]);
    });

    test('what was seen on another device meanwhile is not shown, and '
        'leaves the screen', () async {
      await paired();
      await delivery.received(_message('reply'));
      history([
        {...row(14, '0d', const Duration(hours: 2)), 'seen': true},
        row(13, '0c', const Duration(minutes: 90)),
        {...row(12, '01', const Duration(minutes: 53)), 'seen': true},
      ]);

      await delivery.catchUp();

      expect(app.notifier.shown.map((n) => n.text.title), [
        'Alice replied',
        'Bob mentioned you',
      ]);
      expect(app.notifier.cancelled, hasLength(1));
      expect(app.notifier.screen, hasLength(1));
      expect(received.map((payload) => payload.id), ['01' * 32, '0c' * 32]);
      expect(seen.single.ids, {'0d' * 32, '01' * 32});
    });

    test('without a mark, nothing counts as missed', () async {
      await paired();
      history([row(12, '0b', const Duration(minutes: 2))]);

      await delivery.catchUp();

      expect(app.notifier.shown, isEmpty);
      expect(
        await app.store.historyUpTo(),
        mark.add(const Duration(minutes: 2)),
      );
    });

    test('each push moves the mark', () async {
      await paired();
      await app.store.saveHistoryUpTo(mark);

      await delivery.received(_message('reply'));

      expect(
        await app.store.historyUpTo(),
        DateTime.fromMillisecondsSinceEpoch(1764500000 * 1000, isUtc: true),
      );
      expect(received.single.id, '01' * 32);
    });
  });
}
