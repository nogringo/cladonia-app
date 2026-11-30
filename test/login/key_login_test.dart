import 'dart:convert';

import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_nip46/dostr_nip46.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_server.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;
final _carol = 'cc' * 32;

KeyLogin _roundTrip(KeyLogin login) =>
    KeyLogin.fromJson(jsonDecode(jsonEncode(login)) as Map<String, Object?>);

void main() {
  test('each kind of login reads back what it wrote', () {
    final key = _roundTrip(
      PrivateKeyLogin(pubkey: _alice, privateKey: '01' * 32),
    );
    expect(key, isA<PrivateKeyLogin>());
    expect((key as PrivateKeyLogin).privateKey, '01' * 32);

    final remote = _roundTrip(
      RemoteSignerLogin(
        pubkey: _bob,
        connection: BunkerConnection(
          privateKey: '02' * 32,
          remotePubkey: 'dd' * 32,
          relays: [RelayUrl.parse('wss://relay.example')],
        ),
      ),
    );
    expect(remote.pubkey, _bob);
    final connection = (remote as RemoteSignerLogin).connection;
    expect(connection.remotePubkey, 'dd' * 32);
    expect(connection.relays, ['wss://relay.example']);

    final app = _roundTrip(
      SignerAppLogin(pubkey: _carol, package: 'com.greenart7c3.nostrsigner'),
    );
    expect((app as SignerAppLogin).package, 'com.greenart7c3.nostrsigner');
  });

  test('the store keeps logins with their sessions as secrets', () async {
    final secrets = MemoryStore();
    final store = DeviceStore(secrets: secrets, data: MemoryStore());

    await store.saveLogins({
      _alice: StoredLogin(
        PrivateKeyLogin(pubkey: _alice, privateKey: '01' * 32),
        session: 'token',
      ),
    });

    expect(secrets.values.keys, ['logins']);
    final logins = await store.logins();
    expect(logins[_alice]!.session, 'token');
    expect(logins[_alice]!.login.pubkey, _alice);

    await store.saveLogins({});
    expect(secrets.values, isEmpty);
  });

  test('a login this version cannot read is dropped alone', () async {
    final secrets = MemoryStore()
      ..values['logins'] = jsonEncode({
        _alice: {
          'login': {'method': 'key', 'pubkey': _alice, 'private_key': 'k'},
        },
        _bob: {
          'login': {'method': 'telepathy', 'pubkey': _bob},
        },
      });
    final store = DeviceStore(secrets: secrets, data: MemoryStore());

    expect((await store.logins()).keys, [_alice]);
  });
}
