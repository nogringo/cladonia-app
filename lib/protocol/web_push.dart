import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/ecc/ecc_fp.dart' as fp;
import 'package:pointycastle/export.dart';

import 'base64url.dart';

final _domain = ECCurve_secp256r1();

/// The P-256 key pair and authentication secret a device generates once, so
/// that every payload is encrypted for it alone (RFC 8291).
class DeviceKeys {
  DeviceKeys._(this.privateKey, this.publicKey, this.authSecret);

  factory DeviceKeys.generate([Random? random]) {
    random ??= Random.secure();
    BigInt scalar;
    do {
      scalar = _toBigInt(_randomBytes(random, 32));
    } while (scalar == BigInt.zero || scalar >= _domain.n);
    return DeviceKeys._fromScalar(scalar, _randomBytes(random, 16));
  }

  factory DeviceKeys.fromPrivate(List<int> privateKey, List<int> authSecret) {
    final scalar = _toBigInt(privateKey);
    if (privateKey.length != 32 ||
        scalar == BigInt.zero ||
        scalar >= _domain.n ||
        authSecret.length != 16) {
      throw const FormatException('invalid device keys');
    }
    return DeviceKeys._fromScalar(scalar, Uint8List.fromList(authSecret));
  }

  factory DeviceKeys.fromJson(Map<String, Object?> json) {
    if (json case {
      'private_key': String privateKey,
      'auth_secret': String authSecret,
    }) {
      return DeviceKeys.fromPrivate(
        decodeBase64Url(privateKey),
        decodeBase64Url(authSecret),
      );
    }
    throw const FormatException('invalid device keys');
  }

  static DeviceKeys _fromScalar(BigInt scalar, Uint8List authSecret) {
    final public = (_domain.G * scalar)!;
    return DeviceKeys._(
      _fromBigInt(scalar, 32),
      public.getEncoded(false),
      authSecret,
    );
  }

  final Uint8List privateKey;

  /// Uncompressed: 65 bytes starting with `0x04`.
  final Uint8List publicKey;
  final Uint8List authSecret;

  Map<String, String> toJson() => {
    'private_key': encodeBase64Url(privateKey),
    'auth_secret': encodeBase64Url(authSecret),
  };
}

class DecryptionException implements Exception {
  const DecryptionException(this.message);

  final String message;

  @override
  String toString() => 'DecryptionException: $message';
}

const _saltLength = 16;
const _publicKeyLength = 65;
const _headerLength = _saltLength + 4 + 1 + _publicKeyLength;
const _tagLength = 16;
const _lastRecord = 2;

/// Decrypts a push message: the `aes128gcm` content coding of RFC 8188 in a
/// single record, with the keys of RFC 8291. Returns the payload without its
/// padding.
Uint8List decryptPayload(Uint8List message, DeviceKeys keys) {
  if (message.length < _headerLength + _tagLength ||
      message[20] != _publicKeyLength) {
    throw const DecryptionException('not an aes128gcm message for P-256');
  }
  final recordSize = ByteData.sublistView(message, 16, 20).getUint32(0);
  if (message.length - _headerLength > recordSize) {
    throw const DecryptionException('more than one record');
  }
  final salt = Uint8List.sublistView(message, 0, _saltLength);
  final senderPublic = Uint8List.sublistView(message, 21, _headerLength);
  final sender = _decodePoint(senderPublic);

  final agreement = ECDHBasicAgreement()
    ..init(ECPrivateKey(_toBigInt(keys.privateKey), _domain));
  final secret = _fromBigInt(
    agreement.calculateAgreement(ECPublicKey(sender, _domain)),
    32,
  );
  final keyInfo = BytesBuilder()
    ..add(ascii.encode('WebPush: info\x00'))
    ..add(keys.publicKey)
    ..add(senderPublic);
  final ikm = _hkdf(keys.authSecret, secret, keyInfo.toBytes(), 32);
  final key = _hkdf(
    salt,
    ikm,
    ascii.encode('Content-Encoding: aes128gcm\x00'),
    16,
  );
  final nonce = _hkdf(
    salt,
    ikm,
    ascii.encode('Content-Encoding: nonce\x00'),
    12,
  );

  final cipher = GCMBlockCipher(AESEngine())
    ..init(false, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
  final Uint8List record;
  try {
    record = cipher.process(Uint8List.sublistView(message, _headerLength));
  } on InvalidCipherTextException {
    throw const DecryptionException('the message is not for this device');
  }
  var end = record.length - 1;
  while (end >= 0 && record[end] == 0) {
    end--;
  }
  if (end < 0 || record[end] != _lastRecord) {
    throw const DecryptionException('invalid padding');
  }
  return Uint8List.sublistView(record, 0, end);
}

/// pointycastle accepts any coordinates, so a point off the curve, which could
/// leak the private key through ECDH, is refused here.
ECPoint _decodePoint(Uint8List encoded) {
  final curve = _domain.curve as fp.ECCurve;
  final p = curve.q!;
  final x = _toBigInt(encoded.sublist(1, 33));
  final y = _toBigInt(encoded.sublist(33));
  final a = curve.a!.toBigInteger()!;
  final b = curve.b!.toBigInteger()!;
  if (encoded[0] != 4 ||
      x >= p ||
      y >= p ||
      (y * y - (x * x * x + a * x + b)) % p != BigInt.zero) {
    throw const DecryptionException('the sender key is not on P-256');
  }
  return curve.createPoint(x, y);
}

Uint8List _hkdf(Uint8List salt, Uint8List ikm, Uint8List info, int length) {
  final hkdf = HKDFKeyDerivator(SHA256Digest())
    ..init(HkdfParameters(ikm, length, salt, info));
  final out = Uint8List(length);
  hkdf.deriveKey(null, 0, out, 0);
  return out;
}

Uint8List _randomBytes(Random random, int length) =>
    Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));

BigInt _toBigInt(List<int> bytes) =>
    bytes.fold(BigInt.zero, (value, byte) => (value << 8) | BigInt.from(byte));

Uint8List _fromBigInt(BigInt value, int length) {
  final out = Uint8List(length);
  for (var i = length - 1; i >= 0; i--) {
    out[i] = (value & BigInt.from(0xff)).toInt();
    value >>= 8;
  }
  return out;
}
