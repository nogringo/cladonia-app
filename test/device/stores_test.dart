import 'dart:io';

import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/stores.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_server.dart';

void main() {
  group('FileStore', () {
    late Directory directory;
    late FileStore store;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('cladonia_store');
      store = FileStore(() async => Directory('${directory.path}/state'));
    });

    tearDown(() => directory.delete(recursive: true));

    test('reads nothing before a write', () async {
      expect(await store.read('reception'), isNull);
    });

    test('reads back the last write', () async {
      await store.write('reception', 'first');
      await store.write('reception', 'second');
      expect(await store.read('reception'), 'second');
    });

    test('leaves no temporary file behind', () async {
      await Future.wait([
        for (var i = 0; i < 20; i++) store.write('last_arrival', '$i'),
      ]);
      final names = Directory('${directory.path}/state')
          .listSync()
          .map((entry) => entry.uri.pathSegments.last);
      expect(names, ['last_arrival']);
      expect(
        int.parse((await store.read('last_arrival'))!),
        inInclusiveRange(0, 19),
      );
    });

    test('deletes, even what is not there', () async {
      await store.write('reception', 'value');
      await store.delete('reception');
      await store.delete('reception');
      expect(await store.read('reception'), isNull);
    });
  });

  group('MovingStore', () {
    late MemoryStore to;
    late MemoryStore from;
    late MovingStore store;

    setUp(() {
      to = MemoryStore();
      from = MemoryStore();
      store = MovingStore(to, from);
    });

    test('moves an entry on its first read', () async {
      from.values['pairing'] = 'old';
      expect(await store.read('pairing'), 'old');
      expect(to.values, {'pairing': 'old'});
      expect(from.values, isEmpty);
    });

    test('prefers what it already holds', () async {
      to.values['pairing'] = 'new';
      from.values['pairing'] = 'old';
      expect(await store.read('pairing'), 'new');
      expect(from.values, {'pairing': 'old'});
    });

    test('deletes from both, so nothing comes back', () async {
      to.values['pairing'] = 'new';
      from.values['pairing'] = 'old';
      await store.delete('pairing');
      expect(await store.read('pairing'), isNull);
    });
  });

  test('DeviceStore keeps only the keys and the pairing secret', () async {
    final secrets = MemoryStore();
    final data = MemoryStore();
    final store = DeviceStore(secrets: secrets, data: data);
    await store.keys();
    await store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 1,
        credential: 'credential',
        keys: const [],
      ),
    );
    await store.saveProfiles({'ab': const Profile(name: 'Alice')});
    await store.saveHistoryUpTo(DateTime.utc(2026, 12));
    await store.saveLastArrival(DateTime.utc(2026, 12));
    await store.saveReception(Reception.connection);
    await store.saveOpenChoice({'kind': 'system'});
    await store.saveConversations({});
    await store.saveShowPictures(false);

    expect(secrets.values.keys, unorderedEquals(['device_keys', 'pairing']));
    expect(
      data.values.keys,
      unorderedEquals([
        'profiles',
        'history_up_to',
        'last_arrival',
        'reception',
        'open_choice',
        'conversations',
        'show_pictures',
      ]),
    );
  });
}
