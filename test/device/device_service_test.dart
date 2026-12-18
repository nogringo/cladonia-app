import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/base64url.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/pairing_link.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:cladonia/protocol/web_push.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fake_server.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;

PairingLink _link({String origin = 'https://cladonia.net'}) =>
    PairingLink(code: 'Zm9vYmFyYmF6cXV4cXV1eA', origin: Uri.parse(origin));

void main() {
  late FakeServer server;
  late MemoryStore secrets;
  late DeviceService service;

  setUp(() {
    server = FakeServer();
    secrets = MemoryStore();
    service = DeviceService(
      DeviceStore(secrets: secrets, data: MemoryStore(), random: Random(5)),
      client: server.client,
      device: const ThisDevice(platform: DevicePlatform.android, name: 'Pixel'),
    );
  });

  Future<String> pair(PairingLink link) => service.pair(link);

  void answerDevice({String channel = 'connection', String? endpoint}) =>
      server.on(
        'GET /api/device',
        (_) => json({
          'id': 7,
          'name': 'Pixel',
          'platform': 'android',
          'channel': channel,
          'endpoint': endpoint,
          'keys': [_alice],
        }),
      );

  List<Map<String, Object?>> registrations() => [
    for (final request in server.requests)
      if (request.method == 'PUT' && request.url.path == '/api/device')
        server.bodyOf(request),
  ];

  const endpoint = 'https://ntfy.example/upAbc';

  void answerPairing(String pubkey, {String? credential}) => server.on(
    'POST /api/device/pair',
    (_) => json({'device_id': 7, 'credential': credential, 'pubkey': pubkey}),
  );

  test('a first pairing registers a new device', () async {
    answerPairing(_alice, credential: 'secret');

    expect(await pair(_link()), _alice);

    final pairing = (await service.pairing())!;
    expect(pairing.origin, Uri.parse('https://cladonia.net'));
    expect(pairing.deviceId, 7);
    expect(pairing.credential, 'secret');
    expect(pairing.keys, [_alice]);
    expect(server.requests.single.headers['authorization'], isNull);
  });

  test('a pairing registers the channel in use', () async {
    answerPairing(_alice, credential: 'secret');
    expect(await pair(_link()), _alice);
    var body = server.bodyOf(server.requests.last);
    expect(body['platform'], 'android');
    expect(body['name'], 'Pixel');
    expect(body['channel'], 'connection');
    expect(body.containsKey('endpoint'), isFalse);

    server.on('PUT /api/device', (_) => empty());
    await service.useReception(const Reception(Channel.unifiedpush, endpoint));
    answerPairing(_bob);
    await pair(_link());

    body = server.bodyOf(server.requests.last);
    expect(body['channel'], 'unifiedpush');
    expect(body['endpoint'], endpoint);
  });

  test('what reached a key before pairing is not missed', () async {
    answerPairing(_alice, credential: 'secret');
    final before = DateTime.now().subtract(const Duration(seconds: 1));

    await pair(_link());

    expect((await service.historyUpTo())!.isAfter(before), isTrue);
  });

  test('a second key joins the same device', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    answerPairing(_bob);

    await pair(_link());

    expect(server.requests.last.headers['authorization'], 'Bearer secret');
    expect(
      server.bodyOf(server.requests.last)['public_key'],
      server.bodyOf(server.requests.first)['public_key'],
      reason: 'the device keeps its keys',
    );
    final pairing = (await service.pairing())!;
    expect(pairing.credential, 'secret');
    expect(pairing.keys, [_alice, _bob]);
  });

  test('a device the server forgot pairs again as a new one', () async {
    answerPairing(_alice, credential: 'old');
    await pair(_link());
    server.on('POST /api/device/pair', (request) {
      if (request.headers['authorization'] != null) {
        return json({'error': 'unknown device credential'}, status: 401);
      }
      return json({'device_id': 9, 'credential': 'new', 'pubkey': _bob});
    });

    await pair(_link());

    final pairing = (await service.pairing())!;
    expect(pairing.deviceId, 9);
    expect(pairing.credential, 'new');
    expect(pairing.keys, [_bob]);
  });

  test('a link from another server is refused', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());

    await expectLater(
      pair(_link(origin: 'https://other.example')),
      throwsA(isA<OtherServerException>()),
    );
    expect(server.requests, hasLength(1));
  });

  test('a refused code leaves the device as it was', () async {
    server.on(
      'POST /api/device/pair',
      (_) => json({'error': 'expired'}, status: 404),
    );

    await expectLater(pair(_link()), throwsA(isA<ApiException>()));
    expect(await service.pairing(), isNull);
  });

  test('refresh follows the keys the server has', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    answerPairing(_bob);
    await pair(_link());
    server.on(
      'GET /api/device',
      (_) => json({
        'id': 7,
        'name': 'Mac',
        'platform': 'macos',
        'channel': 'connection',
        'keys': [_bob],
      }),
    );

    expect((await service.refresh())!.keys, [_bob]);
  });

  test('refresh unpairs a device the server forgot', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on(
      'GET /api/device',
      (_) => json({'error': 'unknown device credential'}, status: 401),
    );

    expect(await service.refresh(), isNull);
    expect(await service.pairing(), isNull);
  });

  test('a new channel is registered with the server once', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on('PUT /api/device', (_) => empty());

    const reception = Reception(Channel.unifiedpush, endpoint);
    await service.useReception(reception);
    await service.useReception(reception);

    final body = registrations().single;
    expect(body['channel'], 'unifiedpush');
    expect(body['endpoint'], endpoint);
    expect(body['public_key'], isNotEmpty);
    expect(server.requests.last.headers['authorization'], 'Bearer secret');
    expect(await service.reception(), reception);
  });

  test('an endpoint the server refuses is not kept', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on(
      'PUT /api/device',
      (_) => json({
        'error': 'the endpoint must be a public HTTPS URL',
      }, status: 400),
    );

    await expectLater(
      service.useReception(
        const Reception(Channel.unifiedpush, 'http://10.0.0.2/up'),
      ),
      throwsA(isA<ApiException>()),
    );
    expect(await service.reception(), Reception.connection);
  });

  test('a channel chosen offline reaches the server at refresh', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on('PUT /api/device', (_) => throw const SocketException('offline'));
    await expectLater(
      service.useReception(const Reception(Channel.unifiedpush, endpoint)),
      throwsA(isA<SocketException>()),
    );
    server.on('PUT /api/device', (_) => empty());
    answerDevice();

    await service.refresh();

    expect(registrations().last['endpoint'], endpoint);
  });

  test('refresh registers again an endpoint the server dropped', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on('PUT /api/device', (_) => empty());
    await service.useReception(const Reception(Channel.unifiedpush, endpoint));
    answerDevice(channel: 'unifiedpush', endpoint: endpoint);

    await service.refresh();
    expect(registrations(), hasLength(1));

    answerDevice(channel: 'unifiedpush');
    await service.refresh();
    expect(registrations(), hasLength(2));
    expect(registrations().last['endpoint'], endpoint);
  });

  test('refresh registers again a device that an older version of the app '
      'registered', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on('PUT /api/device', (_) => empty());
    void answerVersion(int? version) => server.on(
      'GET /api/device',
      (_) => json({
        'id': 7,
        'name': 'Pixel',
        'platform': 'android',
        'channel': 'connection',
        'keys': [_alice],
        'payload_version': ?version,
      }),
    );

    // A server that does not keep the version.
    answerVersion(null);
    await service.refresh();
    answerVersion(2);
    await service.refresh();
    expect(registrations(), isEmpty);

    answerVersion(1);
    await service.refresh();
    expect(registrations().single['payload_version'], 2);
  });

  test('what was seen here is told to the server', () async {
    await service.reportSeen(ids: ['01' * 32]);
    expect(server.requests, isEmpty);

    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on('POST /api/device/seen', (_) => empty());
    await service.reportSeen(ids: ['01' * 32]);

    expect(server.bodyOf(server.requests.last), {
      'ids': ['01' * 32],
    });
    expect(server.requests.last.headers['authorization'], 'Bearer secret');
  });

  test('removing the last key unpairs the device', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    answerPairing(_bob);
    await pair(_link());
    server
      ..on('DELETE /api/device/keys/$_alice', (_) => empty())
      ..on('DELETE /api/device/keys/$_bob', (_) => json({}, status: 404));

    expect((await service.removeKey(_alice))!.keys, [_bob]);
    expect(await service.removeKey(_bob), isNull);
    expect(await service.pairing(), isNull);
  });

  test('removing a key from a device the server forgot unpairs it', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    answerPairing(_bob);
    await pair(_link());
    server.on(
      'DELETE /api/device/keys/$_alice',
      (_) => json({'error': 'unknown device'}, status: 401),
    );

    expect(await service.removeKey(_alice), isNull);
    expect(await service.pairing(), isNull);
  });

  test(
    'a mute reaches each key still paired, past keys removed elsewhere',
    () async {
      final carol = 'cc' * 32;
      final target = 'dd' * 32;
      answerPairing(_alice, credential: 'secret');
      await pair(_link());
      answerPairing(_bob);
      await pair(_link());
      server
        ..on('POST /api/device/keys/$_alice/mutes', (_) => empty())
        ..on(
          'POST /api/device/keys/$_bob/mutes',
          (_) => json({'error': 'unknown key'}, status: 404),
        );
      server.requests.clear();

      await service.mute([_alice, _bob, carol], MuteKind.thread, target);

      expect(
        [for (final r in server.requests) r.url.path],
        ['/api/device/keys/$_alice/mutes', '/api/device/keys/$_bob/mutes'],
      );
      expect(server.bodyOf(server.requests.first), {
        'kind': 'thread',
        'target': target,
      });
      expect(server.requests.first.headers['authorization'], 'Bearer secret');
    },
  );

  test('a mute the server refuses is reported', () async {
    answerPairing(_alice, credential: 'secret');
    await pair(_link());
    server.on(
      'POST /api/device/keys/$_alice/mutes',
      (_) => json({'error': 'this key has too many mutes'}, status: 409),
    );

    await expectLater(
      service.mute([_alice], MuteKind.account, _bob),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409),
      ),
    );
  });

  test('keys are kept between launches', () async {
    final first = await DeviceStore(
      secrets: secrets,
      data: MemoryStore(),
    ).keys();
    final second = await DeviceStore(
      secrets: secrets,
      data: MemoryStore(),
    ).keys();
    expect(second.publicKey, first.publicKey);
  });

  test('a payload from the server opens with the stored keys', () async {
    final fixture = jsonDecode(
      File('test/fixtures/server_payloads.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    secrets.values['device_keys'] = jsonEncode({
      'private_key': fixture['device_private'],
      'auth_secret': fixture['auth_secret'],
    });
    final message = decodeBase64Url(
      fixture['payloads']['reply']['message'] as String,
    );

    final payload = await service.open(message);

    expect(payload.type, PayloadType.reply);
    expect(payload.name, 'Alice');
    expect(
      () => service.open(decodeBase64Url('AAAA')),
      throwsA(isA<DecryptionException>()),
    );
  });

  group('logging in', () {
    final secret = '01' * 32;
    final signer = Bip340Signer(secret);
    final pubkey = signer.publicKey;
    final login = PrivateKeyLogin(pubkey: pubkey, privateKey: secret);
    final origin = Uri.parse('https://cladonia.net');

    void answerLogin({int codeStatus = 200}) {
      server.on(
        'POST /api/session',
        (_) => http.Response(
          '{"pubkey":"$pubkey"}',
          200,
          headers: {'set-cookie': 'cladonia_session=t0ken; Path=/api'},
        ),
      );
      server.on(
        'POST /api/devices/pairing',
        (_) => codeStatus == 200
            ? json({'code': 'Zm9vYmFyYmF6cXV4cXV1eA'})
            : json({'error': 'no account'}, status: codeStatus),
      );
      server.on(
        'POST /api/device/pair',
        (_) => json({'device_id': 7, 'credential': 'secret', 'pubkey': pubkey}),
      );
      server.on('DELETE /api/session', (_) => empty());
      server.on('DELETE /api/device/keys/$pubkey', (_) => empty());
    }

    http.Request request(String route) => server.requests.singleWhere(
      (request) => '${request.method} ${request.url.path}' == route,
    );

    test('opens a session, pairs the key and keeps the login', () async {
      answerLogin();

      await service.logIn(origin, login, signer);

      expect(
        request('POST /api/session').headers['authorization'],
        startsWith('Nostr '),
      );
      expect(
        request('POST /api/devices/pairing').headers['cookie'],
        'cladonia_session=t0ken',
      );
      expect(
        server.bodyOf(request('POST /api/device/pair'))['code'],
        'Zm9vYmFyYmF6cXV4cXV1eA',
      );
      expect((await service.pairing())!.keys, [pubkey]);
      final stored = (await service.logins())[pubkey]!;
      expect(stored.session, 't0ken');
      expect((stored.login as PrivateKeyLogin).privateKey, secret);
    });

    test(
      'a key without an account closes its session and keeps nothing',
      () async {
        answerLogin(codeStatus: 403);

        await expectLater(
          service.logIn(origin, login, signer),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 403),
          ),
        );

        expect(
          request('DELETE /api/session').headers['cookie'],
          'cladonia_session=t0ken',
        );
        expect(await service.pairing(), isNull);
        expect(await service.logins(), isEmpty);
      },
    );

    test('a device paired elsewhere does not log in', () async {
      answerLogin();
      await secrets.write(
        'pairing',
        jsonEncode({
          'origin': 'https://other.example',
          'device_id': 1,
          'credential': 'c',
          'keys': [_alice],
        }),
      );

      await expectLater(
        service.logIn(origin, login, signer),
        throwsA(isA<OtherServerException>()),
      );
      expect(server.requests, isEmpty);
    });

    test('removing the key closes its session and forgets its login', () async {
      answerLogin();
      final paired = [_alice, pubkey];
      server.on(
        'POST /api/device/pair',
        (_) => json({
          'device_id': 7,
          'credential': 'secret',
          'pubkey': paired.removeAt(0),
        }),
      );
      await pair(_link());
      await service.logIn(origin, login, signer);

      await service.removeKey(pubkey);

      expect(
        request('DELETE /api/session').headers['cookie'],
        'cladonia_session=t0ken',
      );
      expect(await service.logins(), isEmpty);
      expect((await service.pairing())!.keys, [_alice]);
    });

    test('a session over opens again only with a signer', () async {
      answerLogin();
      await service.logIn(origin, login, signer);
      var sessions = 0;
      server.on('GET /api/account', (request) {
        final fresh = request.headers['cookie'] == 'cladonia_session=n3w';
        return fresh ? json({'account': null}) : json({}, status: 401);
      });
      server.on('POST /api/session', (_) {
        sessions++;
        return http.Response(
          '{}',
          200,
          headers: {'set-cookie': 'cladonia_session=n3w; Path=/api'},
        );
      });

      await expectLater(
        service.withSession(pubkey, (api) => api.membership()),
        throwsA(isA<SessionNeeded>()),
      );
      expect(sessions, 0);

      final membership = await service.withSession(
        pubkey,
        (api) => api.membership(),
        signerOf: (_) => Bip340Signer(secret),
      );

      expect(membership.member, isFalse);
      expect(sessions, 1);
      expect((await service.logins())[pubkey]!.session, 'n3w');
    });

    test(
      'a key removed elsewhere loses its login at the next refresh',
      () async {
        answerLogin();
        await service.logIn(origin, login, signer);
        answerDevice();

        await service.refresh();

        expect((await service.pairing())!.keys, [_alice]);
        expect(await service.logins(), isEmpty);
      },
    );
  });
}
