import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../profiles/profile.dart';
import '../protocol/web_push.dart';

abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The Keychain on macOS, the Keystore on Android.
class KeychainStore implements SecretStore {
  // The legacy Keychain needs no keychain-access-groups entitlement, which
  // would need a provisioning profile for a Developer ID build.
  static const _storage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// This installation's registration with a Cladonia server.
class Pairing {
  const Pairing({
    required this.origin,
    required this.deviceId,
    required this.credential,
    required this.keys,
  });

  factory Pairing.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'origin': String origin,
      'device_id': int deviceId,
      'credential': String credential,
      'keys': List<Object?> keys,
    } =>
      Pairing(
        origin: Uri.parse(origin),
        deviceId: deviceId,
        credential: credential,
        keys: List<String>.unmodifiable(keys),
      ),
    _ => throw const FormatException('invalid pairing'),
  };

  final Uri origin;
  final int deviceId;
  final String credential;

  /// The paired keys in hex, in the order they were added.
  final List<String> keys;

  Pairing withKeys(List<String> keys) => Pairing(
    origin: origin,
    deviceId: deviceId,
    credential: credential,
    keys: List.unmodifiable(keys),
  );

  Map<String, Object?> toJson() => {
    'origin': origin.toString(),
    'device_id': deviceId,
    'credential': credential,
    'keys': keys,
  };
}

class DeviceStore {
  DeviceStore(this._secrets, {this._random});

  final SecretStore _secrets;
  final Random? _random;
  DeviceKeys? _keys;

  static const _keysEntry = 'device_keys';
  static const _pairingEntry = 'pairing';
  static const _profilesEntry = 'profiles';

  /// Generated on first use and kept for the life of the installation.
  Future<DeviceKeys> keys() async {
    if (_keys case final keys?) return keys;
    final stored = await _secrets.read(_keysEntry);
    if (stored != null) {
      return _keys = DeviceKeys.fromJson(_decode(stored));
    }
    final keys = DeviceKeys.generate(_random);
    await _secrets.write(_keysEntry, jsonEncode(keys.toJson()));
    return _keys = keys;
  }

  Future<Pairing?> pairing() async {
    final stored = await _secrets.read(_pairingEntry);
    return stored == null ? null : Pairing.fromJson(_decode(stored));
  }

  Future<void> savePairing(Pairing pairing) =>
      _secrets.write(_pairingEntry, jsonEncode(pairing.toJson()));

  Future<void> clearPairing() => _secrets.delete(_pairingEntry);

  /// The last profiles read for the paired keys, so that they show offline.
  Future<Map<String, Profile>> profiles() async {
    final stored = await _secrets.read(_profilesEntry);
    if (stored == null) return {};
    return {
      for (final MapEntry(:key, :value) in _decode(stored).entries)
        if (value is Map<String, Object?>) key: Profile.fromJson(value),
    };
  }

  Future<void> saveProfiles(Map<String, Profile> profiles) => _secrets.write(
    _profilesEntry,
    jsonEncode({
      for (final MapEntry(:key, :value) in profiles.entries)
        key: value.toJson(),
    }),
  );
}

Map<String, Object?> _decode(String stored) => switch (jsonDecode(stored)) {
  Map<String, Object?> json => json,
  _ => throw const FormatException('invalid stored entry'),
};
