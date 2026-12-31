import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/login/signer_wait.dart';
import 'package:cladonia/messages/moderation.dart';
import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_relay.dart';
import '../support/fake_server.dart';
import '../support/slow_signer.dart';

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

  RelayModeration moderation(
    FakeRelay home, {
    NostrSigner? signer,
    Duration timeout = const Duration(seconds: 3),
  }) {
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
      timeout: timeout,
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

    test('an article or a live is in no inbox, so nothing removes it', () {
      for (final type in [PayloadType.article, PayloadType.live]) {
        final published = event(type);

        expect(canDelete(published), isFalse);
        expect(canRemove(published), isFalse);
        expect(canReportSpam(published), isFalse);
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

  String trashOf(String key) => 'POST /api/device/keys/$key/inbox/remove';

  /// Each request to the server, with its body.
  List<List<Object?>> sent() => [
    for (final request in server.requests)
      ['${request.method} ${request.url.path}', server.bodyOf(request)],
  ];

  group('delete', () {
    test('moves the wrap to the trash, and names it, signed by its '
        'recipient, on its other NIP-17 relays', () async {
      final inbox = await relay(const []);
      final lists = <Nip01Event>[];
      final home = await relay(lists, auth: true);
      lists.add(
        await me.sign(
          Nip01Event(
            pubkey: me.publicKey,
            kind: 10050,
            tags: [
              ['relay', inbox.url],
              ['relay', '${home.url}/dm'],
            ],
            content: '',
          ),
        ),
      );
      server.on(trashOf(me.publicKey), (_) => empty());

      await moderation(home).delete(message.copyWith(keys: [me.publicKey]));

      expect(sent(), [
        [
          trashOf(me.publicKey),
          {
            'ids': [wrapId],
          },
        ],
      ]);
      final request = inbox.published.single;
      expect(request.kind, 5);
      expect(request.pubkey, me.publicKey);
      expect(request.tags, [
        ['e', wrapId],
        ['k', '1059'],
      ]);
      expect(home.published, isEmpty, reason: 'past the trash');
      expect(await store.deletedMessages(), [wrapId]);
    });

    test('only moves it to the trash without a login for its key', () async {
      final home = await relay(const [], auth: true);
      server.on(trashOf(stranger), (_) => empty());

      await moderation(home).delete(message.copyWith(keys: [stranger]));

      expect(sent(), hasLength(1));
      expect(home.published, isEmpty);
      expect(await store.deletedMessages(), [wrapId]);
    });

    test('does nothing when the signer refuses', () async {
      final home = await relay(const [], auth: true);

      await expectLater(
        moderation(
          home,
          signer: _Refusing(me.privateKey!),
        ).delete(message.copyWith(keys: [me.publicKey])),
        throwsA(_failure(PublishFailure.signer)),
      );
      expect(server.requests, isEmpty);
      expect(await store.deletedMessages(), isEmpty);
    });

    test('waits for the signer until the user gives up', () async {
      final home = await relay(const [], auth: true);
      server.on(trashOf(me.publicKey), (_) => empty());
      final signer = SlowSigner(me.privateKey!);

      final deleting = moderation(
        home,
        signer: signer,
        timeout: _short,
      ).delete(message.copyWith(keys: [me.publicKey]), wait: SignerWait());
      await _asked(signer, [5]);
      await Future<void>.delayed(_short * 4);
      expect(server.requests, isEmpty);
      signer.approve();
      await deleting;

      expect(await store.deletedMessages(), [wrapId]);
    });

    test('has a time limit when nobody can give up', () async {
      final home = await relay(const [], auth: true);

      await expectLater(
        moderation(
          home,
          signer: SlowSigner(me.privateKey!),
          timeout: _short,
        ).delete(message.copyWith(keys: [me.publicKey])),
        throwsA(_failure(PublishFailure.signer)),
      );
      expect(server.requests, isEmpty);
    });

    test('does nothing when the user gives up on the signer', () async {
      final home = await relay(const [], auth: true);
      final signer = SlowSigner(me.privateKey!);
      final wait = SignerWait();

      final deleting = expectLater(
        moderation(
          home,
          signer: signer,
        ).delete(message.copyWith(keys: [me.publicKey]), wait: wait),
        throwsA(_failure(PublishFailure.signer)),
      );
      await _asked(signer, [5]);
      expect(wait.asking.value, isTrue);
      wait.cancel();
      await deleting;

      expect(server.requests, isEmpty);
      expect(await store.deletedMessages(), isEmpty);
    });

    test('publishes nothing when the server does not move it', () async {
      final inbox = await relay(const []);
      final lists = <Nip01Event>[];
      final home = await relay(lists, auth: true);
      lists.add(
        await me.sign(
          Nip01Event(
            pubkey: me.publicKey,
            kind: 10050,
            tags: [
              ['relay', inbox.url],
            ],
            content: '',
          ),
        ),
      );
      server.on(
        trashOf(me.publicKey),
        (_) => json({'error': 'unavailable'}, status: 503),
      );

      await expectLater(
        moderation(home).delete(message.copyWith(keys: [me.publicKey])),
        throwsA(isA<ApiException>()),
      );
      expect(inbox.published, isEmpty);
      expect(await store.deletedMessages(), isEmpty);
    });
  });

  group('remove', () {
    test('moves it to the trash of each key paired here, without a '
        'signature', () async {
      final home = await relay(const [], auth: true);
      server
        ..on(trashOf(me.publicKey), (_) => empty())
        ..on(trashOf(stranger), (_) => empty());

      await moderation(
        home,
        signer: _Refusing(me.privateKey!),
      ).remove(reply.copyWith(keys: [me.publicKey, stranger]));

      expect(
        [
          for (final [route, body as Map] in sent()) [route, body['ids']],
        ],
        [
          [
            trashOf(me.publicKey),
            [replyId],
          ],
          [
            trashOf(stranger),
            [replyId],
          ],
        ],
      );
      expect(home.published, isEmpty);
      expect(await store.deletedMessages(), [replyId]);
    });

    test('is undone by a restore', () async {
      final home = await relay(const [], auth: true);
      server
        ..on(trashOf(stranger), (_) => empty())
        ..on('POST /api/device/keys/$stranger/inbox/restore', (_) => empty());
      final removed = reply.copyWith(keys: [stranger]);
      await moderation(home).remove(removed);

      await moderation(home).restore(removed);

      expect(sent().last, [
        'POST /api/device/keys/$stranger/inbox/restore',
        {
          'ids': [replyId],
        },
      ]);
      expect(await store.deletedMessages(), isEmpty);
    });

    test('stays out of the list when the inbox has no room for it', () async {
      final home = await relay(const [], auth: true);
      server
        ..on(trashOf(stranger), (_) => empty())
        ..on(
          'POST /api/device/keys/$stranger/inbox/restore',
          (_) => json({'error': 'the inbox quota is full'}, status: 409),
        );
      final removed = reply.copyWith(keys: [stranger]);
      await moderation(home).remove(removed);

      await expectLater(
        moderation(home).restore(removed),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)),
      );
      expect(await store.deletedMessages(), [replyId]);
    });
  });

  group('reportSpam', () {
    test('removes it, mutes its author and reports it', () async {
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
      server
        ..on(trashOf(me.publicKey), (_) => empty())
        ..on('POST /api/device/keys/${me.publicKey}/mutes', (_) => empty());

      await moderation(home).reportSpam(reply.copyWith(keys: [me.publicKey]));

      final report = home.published.single;
      expect(report.kind, 1984);
      expect(report.pubkey, me.publicKey);
      expect(report.tags, [
        ['e', replyId, 'spam'],
        ['p', spammer],
      ]);
      expect(home.pathOf[report.id], isNot(contains('npub')));
      expect(writes.published, [report]);
      expect(reads.published, isEmpty);
      expect(sent(), [
        [
          trashOf(me.publicKey),
          {
            'ids': [replyId],
          },
        ],
        [
          'POST /api/device/keys/${me.publicKey}/mutes',
          {'kind': 'account', 'target': spammer},
        ],
      ]);
      expect(await store.deletedMessages(), [replyId]);
    });

    test('waits for the relay authentication to be approved too', () async {
      final home = await relay(const [], auth: true);
      server
        ..on(trashOf(me.publicKey), (_) => empty())
        ..on('POST /api/device/keys/${me.publicKey}/mutes', (_) => empty());
      final signer = SlowSigner(me.privateKey!);

      final reporting = moderation(
        home,
        signer: signer,
        timeout: _short,
      ).reportSpam(reply.copyWith(keys: [me.publicKey]), wait: SignerWait());
      await _asked(signer, [1984]);
      signer.approve();
      await _asked(signer, [1984, 22242]);
      await Future<void>.delayed(_short * 4);
      signer.approve();
      await reporting;

      expect(home.published.single.kind, 1984);
    });

    test('is done without the report when the user gives up on the relay '
        'authentication', () async {
      final home = await relay(const [], auth: true);
      server
        ..on(trashOf(me.publicKey), (_) => empty())
        ..on('POST /api/device/keys/${me.publicKey}/mutes', (_) => empty());
      final signer = SlowSigner(me.privateKey!);
      final wait = SignerWait();

      final reporting = moderation(
        home,
        signer: signer,
      ).reportSpam(reply.copyWith(keys: [me.publicKey]), wait: wait);
      await _asked(signer, [1984]);
      signer.approve();
      await _asked(signer, [1984, 22242]);
      wait.cancel();
      await reporting;

      expect(home.published, isEmpty);
      expect(await store.deletedMessages(), [replyId]);
    });

    test('fails without a login for its keys', () async {
      final home = await relay(const [], auth: true);

      await expectLater(
        moderation(home).reportSpam(reply.copyWith(keys: [stranger])),
        throwsA(_failure(PublishFailure.noLogin)),
      );
      expect(server.requests, isEmpty);
    });

    test('does not report when the mute fails', () async {
      final home = await relay(const [], auth: true);
      server
        ..on(trashOf(me.publicKey), (_) => empty())
        ..on(
          'POST /api/device/keys/${me.publicKey}/mutes',
          (_) => throw Exception('offline'),
        );

      await expectLater(
        moderation(home).reportSpam(reply.copyWith(keys: [me.publicKey])),
        throwsA(isA<Exception>()),
      );
      expect(home.published, isEmpty);
    });
  });
}

Matcher _failure(PublishFailure failure) => isA<PublishException>().having(
  (error) => error.failure,
  'failure',
  failure,
);

const _short = Duration(milliseconds: 200);

Future<void> _asked(SlowSigner signer, List<int> kinds) async {
  while (signer.asked.length < kinds.length) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(signer.asked, kinds);
}

class _Refusing extends Bip340Signer {
  _Refusing(super.privateKey);

  @override
  Future<Nip01Event> sign(Nip01Event event) async =>
      throw Exception('declined');
}
