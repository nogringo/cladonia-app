import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/history/history_controller.dart';
import 'package:cladonia/history/history_item.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;
final _now = DateTime.utc(2026, 11, 30, 12);

int _seconds(Duration ago) => _now.subtract(ago).millisecondsSinceEpoch ~/ 1000;

Map<String, Object?> _row(
  int id,
  String event, {
  String? key,
  String type = 'reply',
  Duration ago = const Duration(minutes: 5),
}) => {
  'id': id,
  'created_at': _seconds(ago),
  'body': {
    'v': 1,
    'keys': [key ?? _alice],
    'type': type,
    'at': _seconds(ago),
    'id': event * (64 ~/ event.length),
    'name': 'Alice',
  },
};

/// A direct message's row, with its event as the server gives it.
Map<String, Object?> _dm(int id, String event) => {
  ..._row(id, event, type: 'dm'),
  'event': {'id': event * (64 ~/ event.length), 'kind': 1059},
};

/// As many direct messages as [count], the newest with the id [from].
List<Map<String, Object?>> _dms(int count, {required int from}) => [
  for (var i = 0; i < count; i++)
    _dm(from - i, (from - i).toRadixString(16).padLeft(64, '0')),
];

Payload _push(String event, {Duration ago = Duration.zero}) => Payload(
  version: 1,
  keys: [_alice],
  type: PayloadType.mention,
  at: _now.subtract(ago),
  id: event * 32,
);

void main() {
  late AppHarness app;
  late HistoryController history;
  late List<http.Request> pages;

  setUp(() {
    app = AppHarness();
    pages = [];
    history = HistoryController(
      accounts: app.accounts,
      device: app.device,
      cache: app.cache,
      now: () => _now,
    );
  });

  void answer(List<Map<String, Object?>> rows) => app.server.on(
    'GET /api/device/notifications',
    (request) {
      pages.add(request);
      final before = int.tryParse(request.url.queryParameters['before'] ?? '');
      final limit = int.parse(request.url.queryParameters['limit']!);
      return json({
        'notifications': rows
            .where((row) => before == null || (row['id']! as int) < before)
            .take(limit)
            .toList(),
      });
    },
  );

  Future<void> paired([List<String>? keys]) async {
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: keys ?? [_alice],
      ),
    );
    await history.start();
    await app.accounts.load(refresh: false);
    await pumpEventQueue();
  }

  List<String> events() => [
    for (final item in history.items) item.eventId.substring(0, 2),
  ];

  List<String?> befores() => [
    for (final page in pages) page.url.queryParameters['before'],
  ];

  test('what a gift wrap turned out to be stays when the history names it '
      'again', () {
    Payload row(PayloadType type) => Payload(
      version: 1,
      keys: ['ab' * 32],
      type: type,
      at: DateTime.utc(2026, 12),
      id: 'cd' * 32,
    );
    final fromServer = HistoryItem(payload: row(PayloadType.dm), serverId: 4);
    for (final type in [PayloadType.mail, PayloadType.dmReaction]) {
      final read = HistoryItem(
        payload: row(type).copyWith(participants: ['ef' * 32]),
      );
      expect(fromServer.merge(read).payload.type, type);
      expect(read.merge(fromServer).payload.type, type);
    }
  });

  test('an event that notifies two keys shows once', () async {
    answer([
      _row(12, '01'),
      _row(11, '01', key: _bob, type: 'mention'),
      _row(10, '02', type: 'zap', ago: const Duration(hours: 1)),
    ]);
    await paired([_alice, _bob]);

    expect(events(), ['01', '02']);
    final first = history.items.first;
    expect(first.payload.keys, unorderedEquals([_alice, _bob]));
    expect(first.payload.type, PayloadType.reply);
    expect(first.serverId, 11);
    expect(history.status, HistoryStatus.ready);
    expect(history.hasMore, isFalse);
  });

  test('a push shows at once, and the history takes it over', () async {
    answer([_row(10, '01')]);
    await paired();

    history.received(_push('02'));
    expect(events(), ['02', '01']);
    expect(history.items.first.serverId, isNull);

    answer([_row(11, '02', ago: Duration.zero), _row(10, '01')]);
    await history.refresh();
    expect(events(), ['02', '01']);
    expect(history.items.first.serverId, 11);
  });

  test('tests and summaries stay out of the list', () async {
    answer([]);
    await paired();

    history.received(
      Payload(version: 1, keys: [_alice], type: PayloadType.test, at: _now),
    );
    history.received(
      Payload(
        version: 1,
        keys: [_alice],
        type: PayloadType.summary,
        at: _now,
        count: 3,
      ),
    );

    expect(history.items, isEmpty);
  });

  test('an event deleted on the server leaves the list', () async {
    answer([_row(11, '02'), _row(10, '01')]);
    await paired();
    expect(events(), ['02', '01']);

    answer([_row(11, '02')]);
    await history.refresh();

    expect(events(), ['02']);
  });

  test('a message deleted here leaves the list at once', () async {
    answer([_row(10, '01')]);
    await paired();
    history.received(_push('02'));

    history.hide('02' * 32);
    await pumpEventQueue();

    expect(events(), ['01']);
    expect(app.cache.items.map((item) => item.hidden), [true, false]);
  });

  test('a message deleted from a notification leaves the list at the next '
      'refresh, though it came by push', () async {
    answer([_row(10, '01', ago: const Duration(hours: 1))]);
    await paired();
    history.received(_push('02'));

    await app.device.markDeleted('02' * 32);
    await history.refresh();

    expect(events(), ['01']);
  });

  test('older pages load on demand', () async {
    final rows = [
      for (var i = 0; i < 60; i++)
        _row(
          100 - i,
          i.toRadixString(16).padLeft(2, '0'),
          ago: Duration(minutes: i),
        ),
    ];
    answer(rows);
    await paired();
    expect(history.items, hasLength(HistoryController.pageSize));
    expect(history.hasMore, isTrue);

    await history.loadMore();

    expect(history.items, hasLength(60));
    expect(history.hasMore, isFalse);
    expect(pages.last.url.queryParameters['before'], '51');
  });

  test('what the device kept shows at once, within 7 days', () async {
    app.cache.items = [
      HistoryItem(payload: _push('01', ago: const Duration(days: 1))),
      HistoryItem(payload: _push('02', ago: const Duration(days: 8))),
    ];
    app.server.on(
      'GET /api/device/notifications',
      (_) => json({'error': 'down'}, status: 503),
    );
    await paired();

    expect(events(), ['01']);
    expect(history.status, HistoryStatus.ready);
    expect(app.cache.items, hasLength(1));
  });

  test('with nothing kept and no server, the list says so', () async {
    app.server.on(
      'GET /api/device/notifications',
      (_) => json({'error': 'down'}, status: 503),
    );
    await paired();

    expect(history.status, HistoryStatus.failed);
  });

  test('a removed key takes its notifications away', () async {
    answer([_row(11, '02', key: _bob), _row(10, '01')]);
    await paired([_alice, _bob]);
    app.server.on('DELETE /api/device/keys/$_bob', (_) => empty());

    await app.accounts.remove(_bob);
    await pumpEventQueue();

    expect(events(), ['01']);
  });

  test('unpairing empties the list and what was kept', () async {
    answer([_row(10, '01')]);
    await paired();
    app.server.on('DELETE /api/device/keys/$_alice', (_) => empty());

    await app.accounts.remove(_alice);
    await pumpEventQueue();

    expect(history.items, isEmpty);
    expect(app.cache.items, isEmpty);
  });

  group('private messages', () {
    late FakeOpener opener;

    setUp(() async {
      opener = FakeOpener();
      history = HistoryController(
        accounts: app.accounts,
        device: app.device,
        cache: app.cache,
        messages: opener,
        now: () => _now,
      );
      await app.store.saveLogins({
        _alice: StoredLogin(
          PrivateKeyLogin(pubkey: _alice, privateKey: '11' * 32),
        ),
      });
    });

    List<String> opened() => [
      for (final id in opener.opened) id.substring(0, 2),
    ];

    test('show decrypted, and a copy of my own leaves the list', () async {
      opener.answer = (payload) => switch (payload.id!.substring(0, 2)) {
        '01' => payload.copyWith(
          author: _bob,
          name: 'Bob',
          content: 'Lunch?',
          participants: [_alice, _bob],
        ),
        '02' => null,
        _ => payload,
      };
      answer([_dm(13, '01'), _dm(12, '02'), _dm(11, '03'), _row(10, '04')]);
      await paired();

      expect(events(), ['01', '03', '04']);
      expect(history.items.first.payload.content, 'Lunch?');
      expect(opened(), ['01', '02', '03']);
      // The history gave the events: nothing was read from the server.
      expect(opener.events.first, {'id': '01' * 32, 'kind': 1059});
      expect(
        app.cache.items.where((item) => item.hidden).single.eventId,
        '02' * 32,
      );

      // What was read stays read; only the unread one is tried again.
      await history.refresh();
      await pumpEventQueue();
      expect(events(), ['01', '03', '04']);
      expect(history.items.first.payload.content, 'Lunch?');
      expect(opened(), ['01', '02', '03', '03']);
    });

    test('a first page that shows nothing gives way to the older ones, and '
        'stays out of the way at a refresh', () async {
      opener.answer = (_) => null;
      answer([
        ..._dms(HistoryController.pageSize, from: 200),
        _row(100, 'f1', ago: const Duration(hours: 1)),
        _row(99, 'f2', ago: const Duration(hours: 2)),
      ]);
      await paired();
      await pumpEventQueue(times: 500);

      expect(events(), ['f1', 'f2']);
      expect(history.status, HistoryStatus.ready);
      expect(history.hasMore, isFalse);
      expect(befores(), [null, '151']);

      final shown = <int>[];
      history.addListener(() => shown.add(history.items.length));
      pages.clear();
      await history.refresh();
      await pumpEventQueue();

      expect(shown, everyElement(2), reason: 'the list never went empty');
      expect(befores(), [null, '151']);
      expect(opener.opened, hasLength(HistoryController.pageSize));
    });

    test('older pages that cannot be read say so, instead of an empty '
        'list', () async {
      opener.answer = (_) => null;
      final rows = [
        ..._dms(HistoryController.pageSize, from: 200),
        _row(100, 'f1', ago: const Duration(hours: 1)),
      ];
      app.server.on('GET /api/device/notifications', (request) {
        if (request.url.queryParameters.containsKey('before')) {
          return json({'error': 'down'}, status: 503);
        }
        return json({
          'notifications': rows.take(HistoryController.pageSize).toList(),
        });
      });
      await paired();
      await pumpEventQueue(times: 500);

      expect(history.items, isEmpty);
      expect(history.status, HistoryStatus.failed);

      answer(rows);
      await history.refresh();

      expect(events(), ['f1']);
      expect(history.status, HistoryStatus.ready);
    });

    test('a history that shows nothing is empty once it is read to its '
        'end', () async {
      opener.answer = (_) => null;
      answer(_dms(HistoryController.pageSize + 10, from: 200));
      await paired();
      await pumpEventQueue(times: 500);

      expect(history.items, isEmpty);
      expect(history.status, HistoryStatus.ready);
      expect(history.hasMore, isFalse);
      expect(befores(), [null, '151']);
    });

    test('more hidden messages than the list holds leave room for what '
        'shows', () async {
      opener.answer = (_) => null;
      answer([
        ..._dms(HistoryController.maxItems + 20, from: 1000),
        _row(100, 'f1', ago: const Duration(hours: 1)),
      ]);
      await paired();
      await pumpEventQueue(times: 5000);

      expect(events(), ['f1']);
      expect(history.hasMore, isFalse);
    });

    test('a signer that keeps failing is left alone until a refresh', () async {
      answer([for (var id = 15; id > 10; id--) _dm(id, '0${id - 10}')]);
      await paired();
      expect(opened(), hasLength(3));
      expect(history.items, hasLength(5));

      await history.refresh();
      await pumpEventQueue();
      expect(opened(), hasLength(6));
    });

    test('keys without a login stay as the server says', () async {
      await app.store.saveLogins({});
      answer([_dm(10, '01')]);
      await paired();
      expect(opener.opened, isEmpty);
      expect(events(), ['01']);
    });

    test(
      'a message the notification decrypted is not decrypted again',
      () async {
        answer([]);
        await paired();
        history.received(
          _push('05').copyWith(
            type: PayloadType.dm,
            author: _bob,
            content: 'Hi',
            participants: [_alice, _bob],
          ),
        );
        await pumpEventQueue();
        expect(history.items.single.payload.content, 'Hi');
        expect(opener.opened, isEmpty);
      },
    );
  });
}
