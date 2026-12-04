import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/messages/message_deletion.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_relay.dart';
import '../support/fake_server.dart';

void main() {
  late Bip340Signer me;
  late DeviceStore store;
  late RelayManager relays;
  final started = <FakeRelay>[];
  final wrapId = '0a' * 32;

  setUp(() async {
    me = Bip340Signer(Bip340.generateKeyPair().privateKey);
    store = DeviceStore(secrets: MemoryStore(), data: MemoryStore());
    relays = RelayManager(nostrTransportFactory: webSocketTransportFactory());
    await store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [me.publicKey],
      ),
    );
    await store.saveLogins({
      me.publicKey: StoredLogin(
        PrivateKeyLogin(pubkey: me.publicKey, privateKey: me.privateKey!),
      ),
    });
  });

  tearDown(() async {
    await relays.dispose();
    for (final relay in started) {
      await relay.close();
    }
    started.clear();
  });

  Future<FakeRelay> relay(List<Nip01Event> events, {bool auth = false}) async {
    final relay = await FakeRelay.start(events, auth: auth);
    started.add(relay);
    return relay;
  }

  WrapDeletion deletion(FakeRelay home, {NostrSigner? signer}) {
    final url = RelayUrl.parse(home.url);
    return WrapDeletion(
      device: DeviceService(
        store,
        client: FakeServer().client,
        device: const ThisDevice(platform: DevicePlatform.android, name: 'P'),
      ),
      signerOf: (_) => signer ?? me,
      relays: relays,
      relayOf: (_) => url,
      indexers: const [],
      timeout: const Duration(seconds: 3),
      lookupWait: const Duration(seconds: 1),
    );
  }

  final message = Payload(
    version: 1,
    keys: [],
    type: PayloadType.dm,
    at: DateTime.utc(2026, 12, 4),
    id: wrapId,
    wrapped: true,
  );

  test('names the wrap, signed by its recipient, where the wrap is', () async {
    final inbox = await relay(const []);
    final dmRelays = await me.sign(
      Nip01Event(
        pubkey: me.publicKey,
        kind: 10050,
        tags: [
          ['relay', inbox.url],
        ],
        content: '',
      ),
    );
    final home = await relay([dmRelays], auth: true);

    await deletion(home).delete(message.copyWith(keys: [me.publicKey]));

    for (final relay in [home, inbox]) {
      final request = relay.published.single;
      expect(request.kind, 5);
      expect(request.pubkey, me.publicKey);
      expect(request.tags, [
        ['e', wrapId],
        ['k', '1059'],
      ]);
    }
    expect(await store.deletedMessages(), [wrapId]);
  });

  test('fails when the server relay does not take it', () async {
    final home = await relay(const [], auth: true);
    final gone = deletion(home);
    await home.close();

    await expectLater(
      gone.delete(message.copyWith(keys: [me.publicKey])),
      throwsA(
        isA<DeletionException>().having(
          (error) => error.failure,
          'failure',
          DeletionFailure.relay,
        ),
      ),
    );
    expect(await store.deletedMessages(), isEmpty);
  });

  test('fails without a login for its key', () async {
    final home = await relay(const [], auth: true);

    await expectLater(
      deletion(home).delete(message.copyWith(keys: ['bb' * 32])),
      throwsA(
        isA<DeletionException>().having(
          (error) => error.failure,
          'failure',
          DeletionFailure.noLogin,
        ),
      ),
    );
    expect(home.published, isEmpty);
  });

  test('fails when the signer refuses', () async {
    final home = await relay(const [], auth: true);

    await expectLater(
      deletion(
        home,
        signer: _Refusing(me.privateKey!),
      ).delete(message.copyWith(keys: [me.publicKey])),
      throwsA(
        isA<DeletionException>().having(
          (error) => error.failure,
          'failure',
          DeletionFailure.signer,
        ),
      ),
    );
    expect(home.published, isEmpty);
  });
}

class _Refusing extends Bip340Signer {
  _Refusing(super.privateKey);

  @override
  Future<Nip01Event> sign(Nip01Event event) async =>
      throw Exception('declined');
}
