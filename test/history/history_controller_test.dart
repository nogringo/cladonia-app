import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/history/history_controller.dart';
import 'package:cladonia/history/history_item.dart';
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
    'id': event * 32,
    'name': 'Alice',
  },
};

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
}
