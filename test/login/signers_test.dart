import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/login/signers.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_nip49/dostr_nip49.dart';
import 'package:flutter_test/flutter_test.dart';

final _secret = '01' * 32;
final _pubkey = Bip340Signer(_secret).publicKey;

// NIP-49's example, encrypted with the password "nostr".
const _vector =
    'ncryptsec1qgg9947rlpvqu76pj5ecreduf9jxhselq2nae2kghhvd5g7dgjtcxfqtd67p9m0w57lspw8gsq6yphnm8623nsl8xn9j4jdzz84zm3frztj3z7s35vpzmqf6ksu8r89qk5z2zxfmu5gv8th8wclt0h4p';

void main() {
  test('an nsec gives a login that signs as its key', () {
    final pasted = Signers.parseKey('  ${Nsec(_secret).encode()}\n');

    final login = (pasted! as PastedNsec).login;
    expect(login.signer.publicKey, _pubkey);
    expect(login.login, isA<PrivateKeyLogin>());
    expect(login.login.pubkey, _pubkey);
  });

  test('an ncryptsec waits for its password', () {
    expect(Signers.parseKey(_vector), isA<PastedNcryptsec>());
  });

  test('anything else is no key', () {
    expect(Signers.parseKey(''), isNull);
    expect(Signers.parseKey('npub1xyz'), isNull);
    expect(Signers.parseKey(_secret), isNull);
  });

  test('an ncryptsec opens with its password only', () async {
    final ncryptsec = await Ncryptsec.encrypt(_secret, 'right', logN: 1);

    final login = await Signers.decrypt(ncryptsec, 'right');
    expect(login.login.pubkey, _pubkey);
    await expectLater(
      Signers.decrypt(ncryptsec, 'wrong'),
      throwsA(isA<Nip49WrongPasswordException>()),
    );
  });
}
