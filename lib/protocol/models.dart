import 'base64url.dart';
import 'payload.dart';
import 'web_push.dart';

enum DevicePlatform { android, ios, macos, windows, linux }

enum Channel {
  unifiedpush,

  /// A websocket the device keeps open with the notification service.
  connection,

  /// A channel this version of the app does not know, such as another
  /// device's.
  unknown;

  static Channel parse(String name) => Channel.values.firstWhere(
    (channel) => channel.name == name,
    orElse: () => Channel.unknown,
  );
}

/// How this device receives its notifications.
class Registration {
  const Registration({
    required this.platform,
    required this.name,
    required this.channel,
    required this.keys,
    this.endpoint,
  });

  final DevicePlatform platform;

  /// 1 to 64 characters, shown in the device lists.
  final String name;
  final Channel channel;

  /// The UnifiedPush endpoint, once the distributor gave one.
  final String? endpoint;
  final DeviceKeys keys;

  Map<String, Object?> toJson() => {
    'platform': platform.name,
    'name': name,
    'channel': channel.name,
    'endpoint': ?endpoint,
    'public_key': encodeBase64Url(keys.publicKey),
    'auth_secret': encodeBase64Url(keys.authSecret),
  };
}

class Paired {
  const Paired({
    required this.deviceId,
    required this.credential,
    required this.pubkey,
  });

  factory Paired.fromJson(Map<String, Object?> json) => switch (json) {
    {'device_id': int id, 'pubkey': String pubkey} => Paired(
      deviceId: id,
      credential: json['credential'] as String?,
      pubkey: pubkey,
    ),
    _ => throw const FormatException('invalid pairing answer'),
  };

  final int deviceId;

  /// Only for a new device.
  final String? credential;

  /// The key now paired, in hex.
  final String pubkey;
}

class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.channel,
    required this.keys,
    this.endpoint,
  });

  factory DeviceInfo.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'id': int id,
      'name': String name,
      'platform': String platform,
      'channel': String channel,
      'keys': List<Object?> keys,
    } =>
      DeviceInfo(
        id: id,
        name: name,
        platform: platform,
        channel: Channel.parse(channel),
        endpoint: json['endpoint'] as String?,
        keys: List<String>.unmodifiable(keys),
      ),
    _ => throw const FormatException('invalid device'),
  };

  final int id;
  final String name;
  final String platform;
  final Channel channel;
  final String? endpoint;
  final List<String> keys;
}

/// One of the devices of a key, as the device lists show it.
class DeviceSummary {
  const DeviceSummary({
    required this.id,
    required this.name,
    required this.platform,
    required this.channel,
    required this.pairedAt,
    required this.seenAt,
  });

  factory DeviceSummary.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'id': int id,
      'name': String name,
      'platform': String platform,
      'channel': String channel,
      'paired_at': int pairedAt,
      'seen_at': int seenAt,
    } =>
      DeviceSummary(
        id: id,
        name: name,
        platform: platform,
        channel: Channel.parse(channel),
        pairedAt: _time(pairedAt),
        seenAt: _time(seenAt),
      ),
    _ => throw const FormatException('invalid device'),
  };

  final int id;
  final String name;
  final String platform;
  final Channel channel;
  final DateTime pairedAt;
  final DateTime seenAt;
}

class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.createdAt,
    required this.payload,
  });

  factory HistoryEntry.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'id': int id,
      'created_at': int createdAt,
      'body': Map<String, Object?> body,
    } =>
      HistoryEntry(
        id: id,
        createdAt: _time(createdAt),
        payload: Payload.fromJson(body),
      ),
    _ => throw const FormatException('invalid history entry'),
  };

  /// Pass the smallest one as `before` for the next page.
  final int id;
  final DateTime createdAt;
  final Payload payload;
}

enum Senders {
  everyone,

  /// The keys the key follows and the keys they follow.
  trusted,
  follows,
}

/// A key's settings, shared by all its devices.
class KeySettings {
  const KeySettings({
    required this.replies,
    required this.mentions,
    required this.reactions,
    required this.reposts,
    required this.zaps,
    required this.directMessages,
    required this.senders,
    required this.maxPTags,
  });

  factory KeySettings.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'replies': bool replies,
      'mentions': bool mentions,
      'reactions': bool reactions,
      'reposts': bool reposts,
      'zaps': bool zaps,
      'direct_messages': bool directMessages,
      'senders': String senders,
      'max_p_tags': int maxPTags,
    } =>
      KeySettings(
        replies: replies,
        mentions: mentions,
        reactions: reactions,
        reposts: reposts,
        zaps: zaps,
        directMessages: directMessages,
        senders: Senders.values.firstWhere(
          (value) => value.name == senders,
          orElse: () => throw FormatException('unknown senders $senders'),
        ),
        maxPTags: maxPTags,
      ),
    _ => throw const FormatException('invalid settings'),
  };

  final bool replies;
  final bool mentions;
  final bool reactions;
  final bool reposts;
  final bool zaps;
  final bool directMessages;
  final Senders senders;

  /// An event that tags more keys notifies only as a reply.
  final int maxPTags;

  KeySettings copyWith({
    bool? replies,
    bool? mentions,
    bool? reactions,
    bool? reposts,
    bool? zaps,
    bool? directMessages,
    Senders? senders,
    int? maxPTags,
  }) => KeySettings(
    replies: replies ?? this.replies,
    mentions: mentions ?? this.mentions,
    reactions: reactions ?? this.reactions,
    reposts: reposts ?? this.reposts,
    zaps: zaps ?? this.zaps,
    directMessages: directMessages ?? this.directMessages,
    senders: senders ?? this.senders,
    maxPTags: maxPTags ?? this.maxPTags,
  );

  Map<String, Object?> toJson() => {
    'replies': replies,
    'mentions': mentions,
    'reactions': reactions,
    'reposts': reposts,
    'zaps': zaps,
    'direct_messages': directMessages,
    'senders': senders.name,
    'max_p_tags': maxPTags,
  };
}

enum MuteKind { account, thread }

/// A mute made from the app, kept by Cladonia for notifications only.
class Mute {
  const Mute({required this.kind, required this.target, this.createdAt});

  factory Mute.fromJson(Map<String, Object?> json) => switch (json) {
    {'kind': String kind, 'target': String target, 'created_at': int at} =>
      Mute(
        kind: MuteKind.values.firstWhere(
          (value) => value.name == kind,
          orElse: () => throw FormatException('unknown mute $kind'),
        ),
        target: target,
        createdAt: _time(at),
      ),
    _ => throw const FormatException('invalid mute'),
  };

  final MuteKind kind;

  /// A public key or an event id, in hex.
  final String target;
  final DateTime? createdAt;
}

DateTime _time(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
