import 'package:cladonia/delivery/seen.dart';
import 'package:cladonia/delivery/seen_report.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _alice = 'aa' * 32;
final _root = '0f' * 32;

Payload _event(String id, {int minute = 0, PayloadType? type}) => Payload(
  version: 1,
  keys: [_alice],
  type: type ?? PayloadType.reply,
  at: DateTime.utc(2025, 11, 30, 10, minute),
  id: type == PayloadType.test ? null : id * 32,
  thread: _root,
);

void main() {
  late AppHarness app;

  setUp(() async {
    app = AppHarness();
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    app.server.on('POST /api/device/seen', (_) => empty());
  });

  Iterable<http.Request> said() => app.server.requests.where(
    (request) => request.url.path == '/api/device/seen',
  );

  test('a notification tapped names the events it stood for', () async {
    await app.delivery.show(_event('01'));
    await app.delivery.show(_event('02', minute: 1));

    await SeenReport(app.device).notification(_event('02', minute: 1));

    expect(app.server.bodyOf(said().single), {
      'ids': ['02' * 32, '01' * 32],
    });
  });

  test('a notification gone from the store names its own event', () async {
    await SeenReport(app.device).notification(_event('03'));

    expect(app.server.bodyOf(said().single), {
      'ids': ['03' * 32],
    });
  });

  test('a notification that names no event says nothing', () async {
    await SeenReport(app.device)
        .notification(_event('00', type: PayloadType.test));

    expect(said(), isEmpty);
  });

  test('the list in front says the newest it holds or received', () async {
    final report = SeenReport(app.device);
    await report.everything();
    expect(said(), isEmpty);

    final received = DateTime.utc(2025, 11, 30, 10);
    await app.store.saveHistoryUpTo(received);
    await report.everything(
      listed: received.subtract(const Duration(minutes: 5)),
    );
    await report.everything(listed: received.add(const Duration(minutes: 5)));

    expect(said().map((request) => app.server.bodyOf(request)['up_to']), [
      received.millisecondsSinceEpoch ~/ 1000,
      received.millisecondsSinceEpoch ~/ 1000 + 300,
    ]);
  });

  test('a server that cannot be reached is left alone', () async {
    app.server.on(
      'POST /api/device/seen',
      (_) => json({'error': 'not found'}, status: 404),
    );

    await SeenReport(app.device).notification(_event('01'));
    await SeenReport(app.device).everything(listed: DateTime.utc(2025));
  });

  test('a test asked for here is never part of what was seen', () {
    final everything = Seen(keys: {_alice}, upTo: DateTime.utc(2026));

    expect(everything.covers(_event('01')), isTrue);
    expect(everything.covers(_event('00', type: PayloadType.test)), isFalse);
  });
}
