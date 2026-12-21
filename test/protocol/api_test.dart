import 'dart:math';

import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/base64url.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:cladonia/protocol/web_push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

final _origin = Uri.parse('https://cladonia.net');
final _key = 'ab' * 32;

void main() {
  late FakeServer server;

  setUp(() => server = FakeServer());

  CladoniaApi api({String? credential}) =>
      CladoniaApi(_origin, client: server.client, credential: credential);

  test('pairing sends the code and the registration', () async {
    final keys = DeviceKeys.generate(Random(3));
    server.on(
      'POST /api/device/pair',
      (_) => json({'device_id': 7, 'credential': 'secret', 'pubkey': _key}),
    );

    final paired = await api().pair(
      'the-code',
      Registration(
        platform: DevicePlatform.macos,
        name: 'Mac',
        channel: Channel.connection,
        keys: keys,
      ),
    );

    expect(paired.deviceId, 7);
    expect(paired.credential, 'secret');
    expect(paired.pubkey, _key);
    final request = server.requests.single;
    expect(request.url.toString(), 'https://cladonia.net/api/device/pair');
    expect(request.headers['authorization'], isNull);
    expect(request.headers['content-type'], startsWith('application/json'));
    expect(server.bodyOf(request), {
      'code': 'the-code',
      'platform': 'macos',
      'name': 'Mac',
      'channel': 'connection',
      'public_key': encodeBase64Url(keys.publicKey),
      'auth_secret': encodeBase64Url(keys.authSecret),
      'payload_version': 3,
    });
  });

  test('the credential goes in the Authorization header', () async {
    server.on(
      'GET /api/device',
      (_) => json({
        'id': 7,
        'name': 'Mac',
        'platform': 'macos',
        'channel': 'connection',
        'endpoint': null,
        'keys': [_key],
      }),
    );

    final device = await api(credential: 'secret').device();

    expect(device.keys, [_key]);
    expect(device.channel, Channel.connection);
    expect(device.tellsLastPush, isFalse);
    expect(server.requests.single.headers['authorization'], 'Bearer secret');
  });

  test('errors carry the server reason', () async {
    server.on(
      'POST /api/device/pair',
      (_) => json({
        'error': 'this pairing code is unknown, used or expired',
      }, status: 404),
    );

    await expectLater(
      api().pair(
        'old',
        Registration(
          platform: DevicePlatform.android,
          name: 'Phone',
          channel: Channel.unifiedpush,
          endpoint: 'https://push.example/abc',
          keys: DeviceKeys.generate(Random(4)),
        ),
      ),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'status', 404)
            .having((error) => error.message, 'message', contains('expired')),
      ),
    );
    expect(server.bodyOf(server.requests.single)['endpoint'], isNotNull);
  });

  test('history pages and skips what it cannot read', () async {
    server.on(
      'GET /api/device/notifications',
      (_) => json({
        'notifications': [
          {
            'id': 12,
            'created_at': 1764500000,
            'body': {
              'v': 1,
              'keys': [_key],
              'type': 'mention',
              'at': 1764500000,
              'content': 'hi',
            },
          },
          {'id': 11, 'created_at': 1764400000, 'body': 'broken'},
        ],
      }),
    );

    final history = await api(credential: 'secret')
        .history(before: 20, limit: 50);

    expect(history.single.id, 12);
    expect(history.single.payload.type, PayloadType.mention);
    expect(server.requests.single.url.queryParameters, {
      'before': '20',
      'limit': '50',
    });
  });

  test('what was seen goes as event ids, a time, or both', () async {
    server.on('POST /api/device/seen', (_) => empty());
    final device = api(credential: 'secret');

    await device.seen(ids: ['01' * 32]);
    await device.seen(upTo: DateTime.utc(2025, 11, 30, 10, 53, 20, 900));

    expect(server.bodyOf(server.requests.first), {
      'ids': ['01' * 32],
    });
    expect(server.bodyOf(server.requests.last), {'up_to': 1764500000});
    expect(server.requests.last.headers['authorization'], 'Bearer secret');
  });

  test('a history entry says whether it was seen', () async {
    Map<String, Object?> entry(int id, {bool? seen}) => {
      'id': id,
      'created_at': 1764500000,
      'body': {
        'v': 1,
        'keys': [_key],
        'type': 'mention',
        'at': 1764500000,
      },
      'seen': ?seen,
    };
    server.on(
      'GET /api/device/notifications',
      (_) => json({
        'notifications': [entry(12, seen: true), entry(11)],
      }),
    );

    final history = await api(credential: 'secret').history();

    expect(history.map((entry) => entry.seen), [true, false]);
  });

  test('settings round trip', () async {
    server.on(
      'PUT /api/device/keys/$_key/settings',
      (request) => json(server.bodyOf(request)),
    );
    const settings = KeySettings(
      replies: true,
      mentions: true,
      reactions: false,
      reposts: false,
      zaps: true,
      directMessages: true,
      senders: Senders.trusted,
      maxPTags: 20,
    );

    final saved = await api(credential: 'secret')
        .saveSettings(_key, settings.copyWith(reactions: true));

    expect(saved.reactions, isTrue);
    expect(saved.senders, Senders.trusted);
    expect(server.bodyOf(server.requests.single), {
      'replies': true,
      'mentions': true,
      'reactions': true,
      'reposts': false,
      'zaps': true,
      'direct_messages': true,
      'senders': 'trusted',
      'max_p_tags': 20,
    });
  });

  test('mutes name their kind and target', () async {
    final thread = '01' * 32;
    server
      ..on('POST /api/device/keys/$_key/mutes', (_) => empty())
      ..on('DELETE /api/device/keys/$_key/mutes/thread/$thread', (_) => empty())
      ..on(
        'GET /api/device/keys/$_key/mutes',
        (_) => json({
          'mutes': [
            {'kind': 'thread', 'target': thread, 'created_at': 1764500000},
          ],
        }),
      );
    final device = api(credential: 'secret');

    await device.mute(_key, MuteKind.thread, thread);
    final mutes = await device.mutes(_key);
    await device.unmute(_key, MuteKind.thread, thread);

    expect(server.bodyOf(server.requests.first), {
      'kind': 'thread',
      'target': thread,
    });
    expect(mutes.single.kind, MuteKind.thread);
    expect(mutes.single.target, thread);
    expect(server.requests.last.method, 'DELETE');
  });

  test('a test notification within a minute is refused', () async {
    server.on(
      'POST /api/device/test',
      (_) => json({'error': 'one test notification per minute'}, status: 429),
    );

    await expectLater(
      api(credential: 'secret').requestTest(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 429)),
    );
  });

  test('the devices of a key', () async {
    server.on(
      'GET /api/device/keys/$_key/devices',
      (_) => json({
        'devices': [
          {
            'id': 7,
            'name': 'Mac',
            'platform': 'macos',
            'channel': 'connection',
            'paired_at': 1764500000,
            'seen_at': 1764500100,
          },
          {
            'id': 8,
            'name': 'iPhone',
            'platform': 'ios',
            'channel': 'apns',
            'paired_at': 1764500000,
            'seen_at': 1764500100,
          },
        ],
      }),
    );

    final devices = await api(credential: 'secret').devices(_key);

    expect(devices.map((device) => device.name), ['Mac', 'iPhone']);
    expect(devices.last.channel, Channel.unknown);
  });

  test('a session is the cookie the server sets for a NIP-98 login', () async {
    server.on(
      'POST /api/session',
      (_) => http.Response(
        '{"pubkey":"$_key"}',
        200,
        headers: {
          'set-cookie':
              'cladonia_session=Ab_-9; Path=/api; HttpOnly; SameSite=Strict',
        },
      ),
    );

    expect(api().sessionUrl.toString(), 'https://cladonia.net/api/session');
    expect(await api().openSession('Nostr e30='), 'Ab_-9');
    expect(server.requests.single.headers['authorization'], 'Nostr e30=');
  });

  test('a login answered without a cookie opened no session', () async {
    server.on('POST /api/session', (_) => json({'pubkey': _key}));

    await expectLater(
      api().openSession('Nostr e30='),
      throwsA(isA<FormatException>()),
    );
  });

  test('a session asks for a pairing code with its cookie', () async {
    server.on(
      'POST /api/devices/pairing',
      (_) => json({'code': 'the-code', 'link': 'cladonia://...'}),
    );
    final session = CladoniaApi(
      _origin,
      client: server.client,
      session: 'Ab_-9',
    );

    expect(await session.pairingCode(), 'the-code');
    final request = server.requests.single;
    expect(request.headers['cookie'], 'cladonia_session=Ab_-9');
    expect(request.headers['authorization'], isNull);
  });

  test('a membership reads its invitations and its latest request', () async {
    server.on(
      'GET /api/account',
      (_) => json({
        'pubkey': _key,
        'account': null,
        'invitations': [
          {'account': 5, 'sponsor': 'cd' * 32, 'created_at': 1796000000},
        ],
        'request': {
          'state': 'refused',
          'message': 'hello',
          'created_at': 1795000000,
          'decided_at': 1795100000,
          'again_from': 1797692000,
        },
      }),
    );
    final session = CladoniaApi(_origin, client: server.client, session: 's');

    final membership = await session.membership();

    expect(membership.member, isFalse);
    expect(membership.invitations.single.account, 5);
    expect(membership.invitations.single.sponsor, 'cd' * 32);
    final request = membership.request!;
    expect(request.state, RequestState.refused);
    expect(request.allowsAnother(DateTime.utc(2026, 12, 1)), isFalse);
    expect(request.allowsAnother(DateTime.utc(2027, 1, 1)), isTrue);
  });

  test('a member has an account, whatever else the page holds', () async {
    server.on(
      'GET /api/account',
      (_) => json({
        'account': {'id': 3},
        'invitations': [],
      }),
    );
    final session = CladoniaApi(_origin, client: server.client, session: 's');

    final membership = await session.membership();

    expect(membership.member, isTrue);
    expect(membership.request, isNull);
  });

  test('an operator key reads how many requests wait', () async {
    server.on(
      'GET /api/account',
      (_) => json({
        'account': {'id': 1},
        'invitations': [],
        'operator': {'pending_requests': 2},
      }),
    );
    final session = CladoniaApi(_origin, client: server.client, session: 's');

    final membership = await session.membership();

    expect(membership.operator, isTrue);
    expect(membership.pendingRequests, 2);
  });

  test('an operator lists the requests and answers them', () async {
    server
      ..on(
        'GET /api/admin/requests',
        (_) => json({
          'pending': [
            {
              'id': 4,
              'pubkey': _key,
              'message': 'A friend of Carol',
              'state': 'pending',
              'created_at': 1796000000,
              'decided_at': null,
            },
          ],
          'decided': [
            {
              'id': 3,
              'pubkey': 'cd' * 32,
              'message': 'hello',
              'state': 'withdrawn',
              'created_at': 1795000000,
              'decided_at': 1795100000,
            },
          ],
        }),
      )
      ..on('POST /api/admin/requests/4/accept', (_) => json({'account': 9}))
      ..on('POST /api/admin/requests/3/refuse', (_) => empty())
      ..on('GET /api/plan', (_) => json({'request_again_after_days': 30}));
    final session = CladoniaApi(_origin, client: server.client, session: 's');

    final requests = await session.operatorRequests();
    await session.acceptRequest(4);
    await session.refuseRequest(3);

    expect(requests.pending.single.pubkey, _key);
    expect(requests.pending.single.decidedAt, isNull);
    expect(requests.decided.single.state, RequestState.withdrawn);
    expect(
      requests.decided.single.decidedAt,
      DateTime.utc(2026, 11, 19, 14, 53, 20),
    );
    expect(await session.requestAgainAfterDays(), 30);
    expect(server.requests.map((r) => r.headers['cookie']).toSet(), {
      'cladonia_session=s',
    });
  });

  test('joining goes through the session routes', () async {
    for (final route in [
      'POST /api/invitations/5/accept',
      'DELETE /api/invitations/5',
      'POST /api/request',
      'DELETE /api/request',
    ]) {
      server.on(route, (_) => empty());
    }
    final session = CladoniaApi(_origin, client: server.client, session: 's');

    await session.acceptInvitation(5);
    await session.declineInvitation(5);
    await session.sendRequest('who I am');
    await session.withdrawRequest();

    expect(
      [for (final r in server.requests) '${r.method} ${r.url.path}'],
      [
        'POST /api/invitations/5/accept',
        'DELETE /api/invitations/5',
        'POST /api/request',
        'DELETE /api/request',
      ],
    );
    expect(server.bodyOf(server.requests[2]), {'message': 'who I am'});
  });
}
