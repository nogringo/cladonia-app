import 'dart:convert';
import 'dart:math';

import '../login/key_login.dart';
import '../profiles/profile.dart';
import '../protocol/models.dart';
import '../protocol/web_push.dart';
import 'stores.dart';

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

/// Only the device keys, the pairing credential and the logins are secret.
/// The rest sits in [_data], like the history cache, out of the Keychain,
/// where macOS asks again for each entry whenever the app's signature changes.
class DeviceStore {
  DeviceStore({required this._secrets, required this._data, this._random});

  factory DeviceStore.system() => DeviceStore(
    secrets: KeychainStore(),
    data: FileStore(FileStore.appDirectory),
  );

  final KeyValueStore _secrets;
  final KeyValueStore _data;
  final Random? _random;
  DeviceKeys? _keys;

  static const _keysEntry = 'device_keys';
  static const _pairingEntry = 'pairing';
  static const _loginsEntry = 'logins';
  static const _profilesEntry = 'profiles';
  static const _receptionEntry = 'reception';
  static const _upToEntry = 'history_up_to';
  static const _arrivalEntry = 'last_arrival';
  static const _seenEntry = 'seen_up_to';
  static const _openEntry = 'open_choice';
  static const _conversationsEntry = 'conversations';
  static const _picturesEntry = 'show_pictures';
  static const _languageEntry = 'language';
  static const _filtersEntry = 'sender_filters';
  static const _deletedEntry = 'deleted_messages';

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

  /// The logins go with it: the app keeps them only for paired keys.
  Future<void> clearPairing() async {
    await _secrets.delete(_pairingEntry);
    await _secrets.delete(_loginsEntry);
    await _data.delete(_upToEntry);
    await _data.delete(_arrivalEntry);
    await _data.delete(_seenEntry);
    await _data.delete(_conversationsEntry);
    await _data.delete(_filtersEntry);
    await _data.delete(_deletedEntry);
  }

  /// How the app signs for its keys, by key in hex. A key paired from the
  /// website has none.
  Future<Map<String, StoredLogin>> logins() async {
    final stored = await _secrets.read(_loginsEntry);
    if (stored == null) return {};
    return {
      for (final MapEntry(:key, :value) in _decode(stored).entries)
        if (value is Map<String, Object?>) key: ?_tryLogin(value),
    };
  }

  Future<void> saveLogins(Map<String, StoredLogin> logins) => logins.isEmpty
      ? _secrets.delete(_loginsEntry)
      : _secrets.write(
          _loginsEntry,
          jsonEncode({
            for (final MapEntry(:key, :value) in logins.entries)
              key: value.toJson(),
          }),
        );

  /// The server time up to which this device showed, or summed up, what
  /// reached its keys. Several engines write it.
  Future<DateTime?> historyUpTo() async {
    final seconds = int.tryParse(await _data.read(_upToEntry) ?? '');
    return seconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  Future<void> saveHistoryUpTo(DateTime at) =>
      _data.write(_upToEntry, '${at.millisecondsSinceEpoch ~/ 1000}');

  /// When this device last received a notification, by its own clock.
  /// Several engines write it.
  Future<DateTime?> lastArrival() async {
    final millis = int.tryParse(await _data.read(_arrivalEntry) ?? '');
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> saveLastArrival(DateTime at) =>
      _data.write(_arrivalEntry, '${at.millisecondsSinceEpoch}');

  /// The arrival of the newest notification the list showed when the user
  /// last left it.
  Future<DateTime?> seenUpTo() async {
    final micros = int.tryParse(await _data.read(_seenEntry) ?? '');
    return micros == null
        ? null
        : DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true);
  }

  Future<void> saveSeenUpTo(DateTime at) =>
      _data.write(_seenEntry, '${at.microsecondsSinceEpoch}');

  /// A connection until a UnifiedPush distributor gives an endpoint.
  Future<Reception> reception() async {
    final stored = await _data.read(_receptionEntry);
    return stored == null
        ? Reception.connection
        : Reception.fromJson(_decode(stored));
  }

  Future<void> saveReception(Reception reception) =>
      _data.write(_receptionEntry, jsonEncode(reception.toJson()));

  /// Where this device opens notifications, kept when its pairing goes.
  Future<Map<String, Object?>?> openChoice() async {
    final stored = await _data.read(_openEntry);
    return stored == null ? null : _decode(stored);
  }

  Future<void> saveOpenChoice(Map<String, Object?> choice) =>
      _data.write(_openEntry, jsonEncode(choice));

  /// The events of the notifications on the screen, by thread or
  /// conversation. Several engines write them.
  Future<Map<String, Object?>> conversations() async {
    final stored = await _data.read(_conversationsEntry);
    if (stored == null) return {};
    try {
      return _decode(stored);
    } on FormatException {
      return {};
    }
  }

  Future<void> saveConversations(Map<String, Object?> conversations) =>
      _data.write(_conversationsEntry, jsonEncode(conversations));

  /// The last sender filter read for each key. Several engines write them.
  Future<Map<String, SenderFilter>> senderFilters() async {
    final stored = await _data.read(_filtersEntry);
    if (stored == null) return {};
    try {
      return {
        for (final MapEntry(:key, :value) in _decode(stored).entries)
          if (value is Map<String, Object?>) key: SenderFilter.fromJson(value),
      };
    } on FormatException {
      return {};
    }
  }

  Future<void> saveSenderFilters(Map<String, SenderFilter> filters) =>
      _data.write(
        _filtersEntry,
        jsonEncode({
          for (final MapEntry(:key, :value) in filters.entries)
            key: value.toJson(),
        }),
      );

  /// The ids of the gift wraps deleted from this device, newest last, so
  /// that every engine keeps them out of the list.
  Future<List<String>> deletedMessages() async {
    final stored = await _data.read(_deletedEntry);
    if (stored == null) return [];
    try {
      return [
        if (jsonDecode(stored) case List<Object?> ids)
          for (final id in ids)
            if (id is String) id,
      ];
    } on FormatException {
      return [];
    }
  }

  Future<void> saveDeletedMessages(List<String> ids) =>
      _data.write(_deletedEntry, jsonEncode(ids));

  /// Whether the app loads profile pictures, on by default.
  Future<bool> showPictures() async =>
      await _data.read(_picturesEntry) != 'false';

  Future<void> saveShowPictures(bool show) =>
      _data.write(_picturesEntry, '$show');

  /// The language code chosen for the app, null to follow the system's.
  Future<String?> language() => _data.read(_languageEntry);

  Future<void> saveLanguage(String? language) => language == null
      ? _data.delete(_languageEntry)
      : _data.write(_languageEntry, language);

  /// The last profiles read for the paired keys, so that they show offline.
  Future<Map<String, Profile>> profiles() async {
    final stored = await _data.read(_profilesEntry);
    if (stored == null) return {};
    return {
      for (final MapEntry(:key, :value) in _decode(stored).entries)
        if (value is Map<String, Object?>) key: Profile.fromJson(value),
    };
  }

  Future<void> saveProfiles(Map<String, Profile> profiles) => _data.write(
    _profilesEntry,
    jsonEncode({
      for (final MapEntry(:key, :value) in profiles.entries)
        key: value.toJson(),
    }),
  );
}

/// A login this version cannot read is dropped rather than failing the others.
StoredLogin? _tryLogin(Map<String, Object?> json) {
  try {
    return StoredLogin.fromJson(json);
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

Map<String, Object?> _decode(String stored) => switch (jsonDecode(stored)) {
  Map<String, Object?> json => json,
  _ => throw const FormatException('invalid stored entry'),
};
