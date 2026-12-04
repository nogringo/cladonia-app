import 'dart:async';
import 'dart:convert';

import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/messages/direct_messages.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/app_harness.dart';
import '../support/fake_server.dart';

Bip340Signer _newSigner() => Bip340Signer(Bip340.generateKeyPair().privateKey);

int _seconds(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

/// A NIP-17 message from [from] to [to], wrapped as NIP-59 says.
Future<Nip01Event> _wrap(
  Bip340Signer from,
  String to,
  String content, {
  int kind = 14,
  DateTime? at,
  String? claimedAuthor,
  List<List<String>> tags = const [],
}) async {
  final rumor = Nip01Event(
    pubkey: claimedAuthor ?? from.publicKey,
    kind: kind,
    tags: [
      ['p', to],
      ...tags,
    ],
    content: content,
    createdAt: _seconds(at ?? DateTime.now()),
  );
  final seal = await from.sign(
    Nip01Event(
      pubkey: from.publicKey,
      kind: 13,
      content: await from.encryptNip44(
        plaintext: rumor.toJsonString(),
        recipientPubkey: to,
      ),
    ),
  );
  return _giftWrap(to, seal.toJsonString());
}

/// A NIP-59 gift wrap of [plaintext], whatever it holds.
Future<Nip01Event> _giftWrap(String to, String plaintext) async {
  final wrapper = _newSigner();
  return wrapper.sign(
    Nip01Event(
      pubkey: wrapper.publicKey,
      kind: 1059,
      tags: [
        ['p', to],
      ],
      content: await wrapper.encryptNip44(
        plaintext: plaintext,
        recipientPubkey: to,
      ),
    ),
  );
}

/// A signer that never answers, as a remote signer waiting for approval.
class _SilentSigner implements NostrSigner {
  @override
  Future<String> decryptNip44({
    required String ciphertext,
    required String senderPubkey,
  }) => Completer<String>().future;

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeServer server;
  late DeviceStore store;
  late FakeProfiles profiles;
  late Bip340Signer me;
  late Bip340Signer alice;
  late NostrSigner Function(KeyLogin login) signerOf;

  DirectMessages messages() => DirectMessages(
    device: DeviceService(
      store,
      client: server.client,
      device: const ThisDevice(platform: DevicePlatform.android, name: 'Phone'),
    ),
    signerOf: (login) => signerOf(login),
    profiles: profiles.at,
    timeout: const Duration(milliseconds: 100),
  );

  Payload notified(Nip01Event event, {DateTime? at, String? author}) => Payload(
    version: 1,
    keys: [me.publicKey],
    type: PayloadType.dm,
    at: at ?? DateTime.now(),
    id: event.id,
    author: author,
    name: author == null ? null : 'Alice',
  );

  void served(Nip01Event event) => server.on(
    'GET /api/device/messages/${event.id}',
    (_) => json({'event': event.toJson()}),
  );

  setUp(() async {
    server = FakeServer();
    store = DeviceStore(secrets: MemoryStore(), data: MemoryStore());
    profiles = FakeProfiles();
    me = _newSigner();
    alice = _newSigner();
    signerOf = (login) => switch (login) {
      PrivateKeyLogin(:final privateKey) => Bip340Signer(privateKey),
      _ => throw UnsupportedError('private keys only'),
    };
    profiles.profiles[alice.publicKey] = const Profile(
      name: 'Alice',
      picture: 'https://example.com/alice.png',
    );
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

  test('a gift wrap opens with its sender, profile and text', () async {
    final wrap = await _wrap(alice, me.publicKey, '  See you at noon ');
    served(wrap);

    final opened = await messages().open(notified(wrap));

    expect(opened!.author, alice.publicKey);
    expect(opened.name, 'Alice');
    expect(opened.picture, 'https://example.com/alice.png');
    expect(opened.content, 'See you at noon');
    expect(opened.participants, [alice.publicKey, me.publicKey]..sort());
    expect(opened.id, wrap.id);
    expect(opened.wrapped, isTrue);
    expect(opened.legacy, isFalse);
    expect(server.requests.first.headers['authorization'], 'Bearer secret');
  });

  test('a file message names its sender, not its link', () async {
    final wrap = await _wrap(
      alice,
      me.publicKey,
      'https://f.example',
      kind: 15,
    );
    served(wrap);
    final opened = await messages().open(notified(wrap));
    expect(opened!.author, alice.publicKey);
    expect(opened.content, isNull);
  });

  test('my own copy, an old message and other kinds notify no one', () async {
    final copy = await _wrap(me, me.publicKey, 'Sent from another client');
    final old = await _wrap(
      alice,
      me.publicKey,
      'From an archive',
      at: DateTime.now().subtract(const Duration(days: 3)),
    );
    final note = await _wrap(alice, me.publicKey, 'A public note', kind: 1);
    for (final wrap in [copy, old, note]) {
      served(wrap);
      expect(await messages().open(notified(wrap)), isNull);
    }
  });

  test('a rumor that claims another author notifies no one', () async {
    final bob = _newSigner();
    final forged = await _wrap(
      alice,
      me.publicKey,
      'Trust me',
      claimedAuthor: bob.publicKey,
    );
    served(forged);
    expect(await messages().open(notified(forged)), isNull);
  });

  test('a wrap that holds no message notifies no one', () async {
    // A mail client's label: signed, then wrapped to its author without a seal.
    final label = await me.sign(
      Nip01Event(
        pubkey: me.publicKey,
        kind: 1985,
        tags: [
          ['L', 'mail'],
          ['l', 'read', 'mail'],
        ],
        content: '',
      ),
    );
    final seal = await alice.sign(
      Nip01Event(pubkey: alice.publicKey, kind: 13, content: 'sealed'),
    );
    final other = await alice.sign(
      Nip01Event(pubkey: alice.publicKey, kind: 13, content: 'other'),
    );
    final badSeal = {...seal.toJson(), 'sig': other.sig};
    for (final plaintext in [
      label.toJsonString(),
      jsonEncode(badSeal),
      'not json',
    ]) {
      final wrap = await _giftWrap(me.publicKey, plaintext);
      served(wrap);
      expect(await messages().open(notified(wrap)), isNull, reason: plaintext);
    }
  });

  test('without a login, the message, or an answer, it stays unread', () async {
    final wrap = await _wrap(alice, me.publicKey, 'Hello');
    final payload = notified(wrap);
    // The server no longer has it.
    expect(await messages().open(payload), same(payload));

    served(wrap);
    signerOf = (_) => _SilentSigner();
    expect(await messages().open(payload), same(payload));

    await store.saveLogins({});
    expect(await messages().open(payload), same(payload));
  });

  test('a kind 4 shows its text and keeps what the server said', () async {
    final event = await alice.sign(
      Nip01Event(
        pubkey: alice.publicKey,
        kind: 4,
        tags: [
          ['p', me.publicKey],
        ],
        // ignore: deprecated_member_use
        content: await alice.encryptNip04(
          plaintext: 'Old school',
          recipientPubkey: me.publicKey,
        ),
      ),
    );
    served(event);
    final opened = await messages().open(
      notified(event, author: alice.publicKey),
    );
    expect(opened!.content, 'Old school');
    expect(opened.name, 'Alice');
    expect(opened.wrapped, isFalse, reason: 'it belongs to its author');
    expect(opened.legacy, isTrue);
    expect(profiles.asked, isEmpty);
  });

  test('other notifications pass as they are', () async {
    final reply = Payload(
      version: 1,
      keys: [me.publicKey],
      type: PayloadType.reply,
      at: DateTime.now(),
      id: '01' * 32,
    );
    expect(await messages().open(reply), same(reply));
    expect(server.requests, isEmpty);
  });

  group('a reaction', () {
    void reactions(bool on) => server.on(
      'GET /api/device/keys/${me.publicKey}/settings',
      (_) => json({
        'replies': true,
        'mentions': true,
        'reactions': on,
        'reposts': false,
        'zaps': true,
        'direct_messages': true,
        'senders': 'trusted',
        'max_p_tags': 20,
      }),
    );

    test('shows when the key turned reactions on', () async {
      reactions(true);
      final wrap = await _wrap(alice, me.publicKey, '🔥', kind: 7);
      served(wrap);
      final opened = await messages().open(notified(wrap));

      expect(opened!.type, PayloadType.dmReaction);
      expect(opened.author, alice.publicKey);
      expect(opened.name, 'Alice');
      expect(opened.content, '🔥');
      expect(opened.participants, [alice.publicKey, me.publicKey]..sort());
    });

    test('keeps the image of the custom emoji it names', () async {
      reactions(true);
      final wrap = await _wrap(
        alice,
        me.publicKey,
        ':purple:',
        kind: 7,
        tags: [
          ['emoji', 'purple', 'https://example.com/purple.png'],
          ['emoji', 'unused', 'https://example.com/unused.png'],
          ['emoji', 'plain', 'http://example.com/plain.png'],
        ],
      );
      served(wrap);
      final opened = await messages().open(notified(wrap));

      expect(opened!.content, ':purple:');
      expect(opened.emojis, {'purple': 'https://example.com/purple.png'});
    });

    test('stays hidden while reactions are off, or unknown', () async {
      final wrap = await _wrap(alice, me.publicKey, '+', kind: 7);
      served(wrap);
      // The settings cannot be read.
      expect(await messages().open(notified(wrap)), isNull);

      reactions(false);
      expect(await messages().open(notified(wrap)), isNull);
    });
  });

  group('an email', () {
    test('shows its sender, subject and text', () async {
      final wrap = await _wrap(alice, me.publicKey, kind: 1301, '''
From: ${alice.publicKey}@nostr
Subject: Lunch
Date: Tue, 1 Dec 2026 12:00:00 +0000

Are you free
on Friday?
''');
      served(wrap);
      final opened = await messages().open(notified(wrap));

      expect(opened!.type, PayloadType.mail);
      expect(opened.author, alice.publicKey);
      expect(opened.name, 'Alice');
      expect(opened.picture, 'https://example.com/alice.png');
      expect(opened.subject, 'Lunch');
      expect(opened.content, 'Are you free on Friday?');
      expect(opened.address, isNull);
    });

    test('from outside Nostr names its From header, not the bridge', () async {
      final bridge = _newSigner();
      final wrap = await _wrap(
        bridge,
        me.publicKey,
        kind: 1301,
        tags: [
          ['mail-from', 'bounces@mailer.example'],
        ],
        [
          'From: "Ridgeline Maps" <news@ridgeline.example>',
          'Subject: =?UTF-8?Q?Caf=C3=A9_maps?=',
          'MIME-Version: 1.0',
          'Content-Type: text/html; charset=utf-8',
          '',
          '<html><head><style>p { color: red }</style></head><body>'
              '<p>New&nbsp;<b>trails</b></p><div>this week</div></body></html>',
        ].join('\r\n'),
      );
      served(wrap);
      final opened = await messages().open(notified(wrap));

      expect(opened!.type, PayloadType.mail);
      expect(opened.name, 'Ridgeline Maps');
      expect(opened.address, 'news@ridgeline.example');
      expect(opened.picture, isNull);
      expect(opened.subject, 'Café maps');
      expect(opened.content, 'New trails this week');
      expect(profiles.asked, isEmpty);
    });

    test('too large to travel inline shows only its sender', () async {
      final bridge = _newSigner();
      final wrap = await _wrap(
        bridge,
        me.publicKey,
        kind: 1301,
        tags: [
          ['mail-from', 'bob@example.com'],
          ['x', 'ef' * 32],
        ],
        '',
      );
      served(wrap);
      final opened = await messages().open(notified(wrap));

      expect(opened!.type, PayloadType.mail);
      expect(opened.name, 'bob@example.com');
      expect(opened.address, 'bob@example.com');
      expect(opened.subject, isNull);
      expect(opened.content, isNull);
    });
  });

  test('a long text is cut on a whole character', () async {
    final wrap = await _wrap(alice, me.publicKey, '${'a' * 999}👋👋');
    served(wrap);
    final opened = await messages().open(notified(wrap));
    expect(opened!.content, '${'a' * 999}👋...');
    expect(jsonEncode(opened.toJson()), contains('👋'));
  });

  group("the key's sender filter", () {
    late Bip340Signer stranger;
    String prefixOf(String key) => key.substring(0, 16);

    /// [allowed] keys, null for everyone, as the server sends them.
    void filter({
      List<String>? allowed,
      List<String> muted = const [],
      String etag = '"v1"',
    }) => server.on('GET /api/device/keys/${me.publicKey}/senders', (request) {
      if (request.headers['if-none-match'] == etag) {
        return http.Response('', 304, headers: {'etag': etag});
      }
      final prefixes = [for (final key in allowed ?? <String>[]) prefixOf(key)]
        ..sort();
      return http.Response(
        jsonEncode({
          'senders': 'trusted',
          'allowed': allowed == null
              ? null
              : base64.encode([
                  for (final prefix in prefixes)
                    for (var i = 0; i < 16; i += 2)
                      int.parse(prefix.substring(i, i + 2), radix: 16),
                ]),
          'muted': muted,
        }),
        200,
        headers: {'content-type': 'application/json', 'etag': etag},
      );
    });

    Future<Payload?> from(Bip340Signer sender, {int kind = 14}) async {
      final wrap = await _wrap(sender, me.publicKey, 'Hi', kind: kind);
      served(wrap);
      return messages().open(notified(wrap));
    }

    setUp(() => stranger = _newSigner());

    test('lets through only the keys it allows', () async {
      filter(allowed: [alice.publicKey, _newSigner().publicKey]);

      expect((await from(alice))!.author, alice.publicKey);
      expect(await from(stranger), isNull);
    });

    test('leaves out muted senders', () async {
      filter(muted: [alice.publicKey]);

      expect(await from(alice), isNull);
      expect((await from(stranger))!.author, stranger.publicKey);
    });

    test('lets emails from strangers through, but not muted ones', () async {
      filter(allowed: [alice.publicKey], muted: [_newSigner().publicKey]);
      final email = 'Subject: Hello\r\n\r\nA first email';
      final wrap = await _wrap(stranger, me.publicKey, email, kind: 1301);
      served(wrap);
      expect((await messages().open(notified(wrap)))!.type, PayloadType.mail);

      filter(muted: [stranger.publicKey], etag: '"v2"');
      expect(await messages().open(notified(wrap)), isNull);
    });

    test('is kept, and asked again with its etag', () async {
      filter(allowed: [alice.publicKey]);
      await from(alice);

      final filters = await store.senderFilters();
      expect(filters[me.publicKey]!.etag, '"v1"');
      // A new engine, with nothing in memory: the server says it is unchanged.
      expect(await from(stranger), isNull);
      final asked = server.requests
          .where((request) => request.url.path.endsWith('/senders'))
          .toList();
      expect(asked.last.headers['if-none-match'], '"v1"');
    });

    test(
      'serves as it was last read while the server cannot be reached',
      () async {
        filter(allowed: [alice.publicKey]);
        await from(alice);
        server.on(
          'GET /api/device/keys/${me.publicKey}/senders',
          (_) => throw Exception('offline'),
        );

        expect(await from(stranger), isNull);
      },
    );

    test('lets everyone through until it is read once', () async {
      expect((await from(stranger))!.author, stranger.publicKey);
    });
  });
}
