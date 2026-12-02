import 'package:cladonia/profiles/profile_source.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_relay.dart';

void main() {
  late Bip340Signer alice;
  late RelayManager relays;
  final started = <FakeRelay>[];

  setUp(() {
    alice = Bip340Signer(Bip340.generateKeyPair().privateKey);
    relays = RelayManager(nostrTransportFactory: webSocketTransportFactory());
  });

  tearDown(() async {
    await relays.dispose();
    for (final relay in started) {
      await relay.close();
    }
    started.clear();
  });

  Future<FakeRelay> relay(
    List<Nip01Event> events, {
    bool silent = false,
  }) async {
    final relay = await FakeRelay.start(events, silent: silent);
    started.add(relay);
    return relay;
  }

  Future<Nip01Event> profile(String name, {int age = 0}) => alice.sign(
    Nip01Event(
      pubkey: alice.publicKey,
      kind: 0,
      content: '{"name":"$name"}',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 - age,
    ),
  );

  Future<Nip01Event> relayList(String url) => alice.sign(
    Nip01Event(
      pubkey: alice.publicKey,
      kind: 10002,
      tags: [
        ['r', url],
      ],
      content: '',
    ),
  );

  test(
    'the newest profile comes from the write relays of the relay list',
    () async {
      final outbox = await relay([await profile('Alice')]);
      final indexer = await relay([
        await profile('Old Alice', age: 3600),
        await relayList(outbox.url),
      ]);

      final found = await OutboxProfileSource(relays, [
        indexer.url,
      ]).fetch([alice.publicKey]);

      expect(found[alice.publicKey]?.name, 'Alice');
      expect(outbox.requests, 1);
    },
  );

  test('a relay that never answers does not hold back the others', () async {
    final silent = await relay(const [], silent: true);
    final indexer = await relay([await profile('Alice')]);
    final source = OutboxProfileSource(
      relays,
      [silent.url, indexer.url],
      answerWithin: const Duration(seconds: 1),
      timeout: const Duration(seconds: 10),
    );

    final watch = Stopwatch()..start();
    final found = await source.fetch([alice.publicKey]);

    expect(found[alice.publicKey]?.name, 'Alice');
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    expect(silent.requests, greaterThan(0));
  });

  test('a key found nowhere is left out', () async {
    final indexer = await relay(const []);

    final found = await OutboxProfileSource(relays, [
      indexer.url,
    ]).fetch([alice.publicKey]);

    expect(found, isEmpty);
  });
}
