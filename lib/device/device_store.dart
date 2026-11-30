import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../profiles/profile.dart';
import '../protocol/models.dart';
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

/// How this device receives its notifications, as the server should know it.
class Reception {
  const Reception(this.channel, [this.endpoint]);

  factory Reception.fromJson(Map<String, Object?> json) => switch (json) {
    {'channel': String channel} => Reception(
      Channel.parse(channel),
      json['endpoint'] as String?,
    ),
    _ => throw const FormatException('invalid reception'),
  };

  static const connection = Reception(Channel.connection);

  final Channel channel;

  /// Given by the UnifiedPush distributor.
  final String? endpoint;

  Map<String, Object?> toJson() => {
    'channel': channel.name,
    'endpoint': ?endpoint,
  };

  @override
  bool operator ==(Object other) =>
      other is Reception &&
      other.channel == channel &&
      other.endpoint == endpoint;

  @override
  int get hashCode => Object.hash(channel, endpoint);
}

class DeviceStore {
  DeviceStore(this._secrets, {this._random});

  final SecretStore _secrets;
  final Random? _random;
  DeviceKeys? _keys;

  static const _keysEntry = 'device_keys';
  static const _pairingEntry = 'pairing';
  static const _profilesEntry = 'profiles';
  static const _receptionEntry = 'reception';
  static const _upToEntry = 'history_up_to';
  static const _arrivalEntry = 'last_arrival';
  static const _openEntry = 'open_choice';
  static const _conversationsEntry = 'conversations';
  static const _picturesEntry = 'show_pictures';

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

  Future<void> clearPairing() async {
    await _secrets.delete(_pairingEntry);
    await _secrets.delete(_upToEntry);
    await _secrets.delete(_arrivalEntry);
    await _secrets.delete(_conversationsEntry);
  }

  /// The server time up to which this device showed, or summed up, what
  /// reached its keys. Several engines write it.
  Future<DateTime?> historyUpTo() async {
    final seconds = int.tryParse(await _secrets.read(_upToEntry) ?? '');
    return seconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  Future<void> saveHistoryUpTo(DateTime at) =>
      _secrets.write(_upToEntry, '${at.millisecondsSinceEpoch ~/ 1000}');

  /// When this device last received a notification, by its own clock.
  /// Several engines write it.
  Future<DateTime?> lastArrival() async {
    final millis = int.tryParse(await _secrets.read(_arrivalEntry) ?? '');
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> saveLastArrival(DateTime at) =>
      _secrets.write(_arrivalEntry, '${at.millisecondsSinceEpoch}');

  /// A connection until a UnifiedPush distributor gives an endpoint.
  Future<Reception> reception() async {
    final stored = await _secrets.read(_receptionEntry);
    return stored == null
        ? Reception.connection
        : Reception.fromJson(_decode(stored));
  }

  Future<void> saveReception(Reception reception) =>
      _secrets.write(_receptionEntry, jsonEncode(reception.toJson()));

  /// Where this device opens notifications, kept when its pairing goes.
  Future<Map<String, Object?>?> openChoice() async {
    final stored = await _secrets.read(_openEntry);
    return stored == null ? null : _decode(stored);
  }

  Future<void> saveOpenChoice(Map<String, Object?> choice) =>
      _secrets.write(_openEntry, jsonEncode(choice));

  /// The events of the notifications on the screen, by thread or
  /// conversation. Several engines write them.
  Future<Map<String, Object?>> conversations() async {
    final stored = await _secrets.read(_conversationsEntry);
    if (stored == null) return {};
    try {
      return _decode(stored);
    } on FormatException {
      return {};
    }
  }

  Future<void> saveConversations(Map<String, Object?> conversations) =>
      _secrets.write(_conversationsEntry, jsonEncode(conversations));

  /// Whether the app loads profile pictures, on by default.
  Future<bool> showPictures() async =>
      await _secrets.read(_picturesEntry) != 'false';

  Future<void> saveShowPictures(bool show) =>
      _secrets.write(_picturesEntry, '$show');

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
