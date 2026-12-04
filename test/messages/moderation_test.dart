import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/messages/moderation.dart';
import 'package:cladonia/profiles/profile.dart';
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
  late FakeServer server;
  late RelayManager relays;
  final started = <FakeRelay>[];
  final wrapId = '0a' * 32;
  final replyId = '0c' * 32;
  final spammer = '0d' * 32;
  final stranger = 'bb' * 32;

  setUp(() async {
    me = Bip340Signer(Bip340.generateKeyPair().privateKey);
    store = DeviceStore(secrets: MemoryStore(), data: MemoryStore());
    server = FakeServer();
    relays = RelayManager(nostrTransportFactory: webSocketTransportFactory());
    await store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [me.publicKey, stranger],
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

  RelayModeration moderation(FakeRelay home, {NostrSigner? signer}) {
    final url = RelayUrl.parse(home.url);
    return RelayModeration(
      device: DeviceService(
        store,
        client: server.client,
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

  final reply = Payload(
    version: 1,
    keys: [],
    type: PayloadType.reply,
    at: DateTime.utc(2026, 12, 4),
    id: replyId,
    author: spammer,
  );

  group('what is offered', () {
    Payload event(PayloadType type, {bool legacy = false}) => Payload(
      version: 1,
      keys: [],
      type: type,
      at: DateTime.utc(2026, 12, 4),
      id: replyId,
      author: spammer,
      legacy: legacy,
    );

    test('every event that reached an inbox can leave it', () {
      for (final type in [
        PayloadType.reply,
        PayloadType.mention,
        PayloadType.reaction,
        PayloadType.repost,
        PayloadType.zap,
      ]) {
        expect(canRemove(event(type)), isTrue, reason: type.name);
        expect(canDelete(event(type)), isFalse, reason: type.name);
      }
      expect(canRemove(event(PayloadType.dm, legacy: true)), isTrue);
      expect(canDelete(event(PayloadType.dm, legacy: true)), isFalse);
    });

    test('a gift wrap is deleted, never removed nor reported', () {
      for (final wrap in [
        message,
        message.copyWith(type: PayloadType.dmReaction),
        message.copyWith(type: PayloadType.mail),
      ]) {
        expect(canDelete(wrap), isTrue, reason: wrap.type.name);
        expect(canRemove(wrap), isFalse, reason: wrap.type.name);
        expect(canReportSpam(wrap), isFalse, reason: wrap.type.name);
      }
    });

    test('a private message decrypted before wraps were marked stays', () {
      final old = event(PayloadType.dm).copyWith(participants: [spammer]);

      expect(canDelete(old), isFalse);
      expect(canRemove(old), isFalse);
      expect(canReportSpam(old), isFalse);
    });

    test('a zap is removed but not reported, its receipt being the '
        "LNURL server's", () {
      expect(canReportSpam(event(PayloadType.zap)), isFalse);
      expect(canReportSpam(event(PayloadType.reaction)), isTrue);
      expect(canReportSpam(event(PayloadType.repost)), isTrue);
      expect(canReportSpam(event(PayloadType.dm, legacy: true)), isTrue);
    });
  });

  group('delete', () {
    test(
      'names the wrap, signed by its recipient, where the wrap is',
      () async {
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

        await moderation(home).delete(message.copyWith(keys: [me.publicKey]));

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
      },
    );

    test('fails when the server relay does not take it', () async {
      final home = await relay(const [], auth: true);
      final gone = moderation(home);
      await home.close();

      await expectLater(
        gone.delete(message.copyWith(keys: [me.publicKey])),
        throwsA(_failure(PublishFailure.relay)),
      );
      expect(await store.deletedMessages(), isEmpty);
    });

    test('fails without a login for its key', () async {
      final home = await relay(const [], auth: true);

      await expectLater(
        moderation(home).delete(message.copyWith(keys: [stranger])),
        throwsA(_failure(PublishFailure.noLogin)),
      );
      expect(home.published, isEmpty);
    });

    test('fails when the signer refuses', () async {
      final home = await relay(const [], auth: true);

      await expectLater(
        moderation(
          home,
          signer: _Refusing(me.privateKey!),
        ).delete(message.copyWith(keys: [me.publicKey])),
        throwsA(_failure(PublishFailure.signer)),
      );
      expect(home.published, isEmpty);
    });
  });

  group('remove', () {
    test('asks the space of each key logged in here to drop it', () async {
      final home = await relay(const [], auth: true);

      await moderation(home)
          .remove(reply.copyWith(keys: [me.publicKey, stranger]));

      final request = home.published.single;
      expect(request.kind, 5);
      expect(request.pubkey, me.publicKey);
      expect(request.tags, [
        ['e', replyId],
      ]);
      expect(home.pathOf[request.id], '/${npubOf(me.publicKey)}');
      expect(await store.deletedMessages(), [replyId]);
    });

    test('fails without a login for its keys', () async {
      final home = await relay(const [], auth: true);

      await expectLater(
        moderation(home).remove(reply.copyWith(keys: [stranger])),
        throwsA(_failure(PublishFailure.noLogin)),
      );
      expect(home.published, isEmpty);
    });
  });

  group('reportSpam', () {
    test('removes it, mutes its author and reports both', () async {
      final writes = await relay(const []);
      final reads = await relay(const []);
      final relayList = await me.sign(
        Nip01Event(
          pubkey: me.publicKey,
          kind: 10002,
          tags: [
            ['r', writes.url, 'write'],
            ['r', reads.url, 'read'],
          ],
          content: '',
        ),
      );
      final home = await relay([relayList], auth: true);
      server.on('POST /api/device/keys/${me.publicKey}/mutes', (_) => empty());

      await moderation(home).reportSpam(reply.copyWith(keys: [me.publicKey]));

      final [removal, report] = home.published;
      expect(removal.kind, 5);
      expect(home.pathOf[removal.id], '/${npubOf(me.publicKey)}');
      expect(report.kind, 1984);
      expect(report.pubkey, me.publicKey);
      expect(report.tags, [
        ['e', replyId, 'spam'],
        ['p', spammer],
      ]);
      expect(home.pathOf[report.id], isNot(contains('npub')));
      expect(writes.published, [report]);
      expect(reads.published, isEmpty);
      expect(
        [for (final request in server.requests) server.bodyOf(request)],
        [
          {'kind': 'account', 'target': spammer},
        ],
      );
      expect(await store.deletedMessages(), [replyId]);
    });

    test('does not report when the mute fails', () async {
      final home = await relay(const [], auth: true);
      server.on(
        'POST /api/device/keys/${me.publicKey}/mutes',
        (_) => throw Exception('offline'),
      );

      await expectLater(
        moderation(home).reportSpam(reply.copyWith(keys: [me.publicKey])),
        throwsA(isA<Exception>()),
      );
      expect([for (final event in home.published) event.kind], [5]);
    });
  });
}

Matcher _failure(PublishFailure failure) => isA<PublishException>().having(
  (error) => error.failure,
  'failure',
  failure,
);

class _Refusing extends Bip340Signer {
  _Refusing(super.privateKey);

  @override
  Future<Nip01Event> sign(Nip01Event event) async =>
      throw Exception('declined');
}
