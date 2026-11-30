import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cladonia/protocol/base64url.dart';
import 'package:cladonia/protocol/web_push.dart';
import 'package:flutter_test/flutter_test.dart';

// RFC 8291, appendix A.
const _plaintext = 'V2hlbiBJIGdyb3cgdXAsIEkgd2FudCB0byBiZSBhIHdhdGVybWVsb24';
const _devicePrivate = 'q1dXpw3UpT5VOmu_cf_v6ih07Aems3njxI-JWgLcM94';
const _devicePublic =
    'BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4';
const _authSecret = 'BTBZMqHH6r4Tts7J_aSIgg';
const _message =
    'DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN';

DeviceKeys _rfcKeys() => DeviceKeys.fromPrivate(
  decodeBase64Url(_devicePrivate),
  decodeBase64Url(_authSecret),
);

void main() {
  test('the RFC 8291 message decrypts', () {
    final plain = decryptPayload(decodeBase64Url(_message), _rfcKeys());
    expect(plain, decodeBase64Url(_plaintext));
  });

  test('the public key follows from the private key', () {
    expect(encodeBase64Url(_rfcKeys().publicKey), _devicePublic);
  });

  test('payloads the server encrypted decrypt to the JSON it wrote', () {
    final fixture = jsonDecode(
      File('test/fixtures/server_payloads.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final keys = DeviceKeys.fromPrivate(
      decodeBase64Url(fixture['device_private'] as String),
      decodeBase64Url(fixture['auth_secret'] as String),
    );
    final payloads = fixture['payloads'] as Map<String, dynamic>;
    for (final payload in payloads.values.cast<Map<String, dynamic>>()) {
      final message = decodeBase64Url(payload['message'] as String);
      expect(message, hasLength(2150), reason: 'every payload has one size');
      expect(utf8.decode(decryptPayload(message, keys)), payload['json']);
    }
  });

  test('a message for another device is refused', () {
    final other = DeviceKeys.generate(Random(1));
    expect(
      () => decryptPayload(decodeBase64Url(_message), other),
      throwsA(isA<DecryptionException>()),
    );
  });

  test('a tampered message is refused', () {
    final message = decodeBase64Url(_message);
    message[message.length - 20] ^= 1;
    expect(
      () => decryptPayload(message, _rfcKeys()),
      throwsA(isA<DecryptionException>()),
    );
  });

  test('a sender key off the curve is refused', () {
    final message = decodeBase64Url(_message);
    message[21 + 64] ^= 1;
    expect(
      () => decryptPayload(message, _rfcKeys()),
      throwsA(
        isA<DecryptionException>().having(
          (error) => error.message,
          'message',
          contains('not on P-256'),
        ),
      ),
    );
  });

  test('a truncated message is refused', () {
    expect(
      () => decryptPayload(Uint8List(40), _rfcKeys()),
      throwsA(isA<DecryptionException>()),
    );
  });

  test('generated keys have the sizes the server checks', () {
    final keys = DeviceKeys.generate();
    expect(keys.privateKey, hasLength(32));
    expect(keys.publicKey, hasLength(65));
    expect(keys.publicKey.first, 4);
    expect(keys.authSecret, hasLength(16));
  });

  test('keys survive their JSON', () {
    final keys = DeviceKeys.generate(Random(2));
    final back = DeviceKeys.fromJson(keys.toJson());
    expect(back.privateKey, keys.privateKey);
    expect(back.publicKey, keys.publicKey);
    expect(back.authSecret, keys.authSecret);
  });
}
