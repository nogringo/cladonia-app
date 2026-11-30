import 'dart:convert';

import 'package:cladonia/protocol/nip98.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('signs a kind 27235 for one method on one url', () async {
    final signer = Bip340Signer('01' * 32);
    final url = Uri.parse('https://cladonia.net/api/session');

    final header = await nip98Authorization(
      signer,
      url,
      'POST',
      now: DateTime.utc(2026, 11, 30, 12),
    );

    expect(header, startsWith('Nostr '));
    final event = Nip01Event.fromJson(
      jsonDecode(utf8.decode(base64.decode(header.substring(6))))
          as Map<String, Object?>,
    );
    expect(event.kind, 27235);
    expect(event.pubkey, signer.publicKey);
    expect(event.createdAt, 1796040000);
    expect(event.content, '');
    expect(event.tags, [
      ['u', 'https://cladonia.net/api/session'],
      ['method', 'POST'],
    ]);
    expect(await const Bip340EventVerifier().verify(event), isTrue);
  });
}
