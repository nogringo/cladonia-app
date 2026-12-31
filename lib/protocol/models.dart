import 'dart:convert';
import 'dart:typed_data';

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
    'payload_version': payloadVersion,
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

/// What became of a push to the device's UnifiedPush endpoint.
enum PushOutcome {
  /// The push server took it, which does not say that it reached the device.
  accepted,
  refused,

  /// Given up after several tries.
  failed,

  /// An outcome this version of the app does not know.
  unknown;

  static PushOutcome parse(String name) => PushOutcome.values.firstWhere(
    (outcome) => outcome.name == name,
    orElse: () => PushOutcome.unknown,
  );
}

class LastPush {
  const LastPush(this.outcome, {this.status});

  factory LastPush.fromJson(Map<String, Object?> json) => switch (json) {
    {'outcome': String outcome} => LastPush(
      PushOutcome.parse(outcome),
      status: json['status'] as int?,
    ),
    _ => throw const FormatException('invalid last push'),
  };

  final PushOutcome outcome;

  /// The HTTP status of the push server, null when it did not answer.
  final int? status;
}

class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.channel,
    required this.keys,
    this.endpoint,
    this.payloadVersion,
    this.tellsLastPush = false,
    this.lastPush,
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
        payloadVersion: json['payload_version'] as int?,
        tellsLastPush: json.containsKey('last_push'),
        lastPush: switch (json['last_push']) {
          final Map<String, Object?> push => LastPush.fromJson(push),
          _ => null,
        },
      ),
    _ => throw const FormatException('invalid device'),
  };

  final int id;
  final String name;
  final String platform;
  final Channel channel;
  final String? endpoint;
  final List<String> keys;

  /// The payload version the device registered, null from a server that
  /// does not keep it.
  final int? payloadVersion;

  /// False from a server that does not keep [lastPush].
  final bool tellsLastPush;

  /// The last push to [endpoint], null until one ends after the device
  /// registered it or asked for a test.
  final LastPush? lastPush;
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
    this.event,
    this.seen = false,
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
        event: switch (json['event']) {
          final Map<String, Object?> event => event,
          _ => null,
        },
        seen: json['seen'] == true,
      ),
    _ => throw const FormatException('invalid history entry'),
  };

  /// Pass the smallest one as `before` for the next page.
  final int id;
  final DateTime createdAt;
  final Payload payload;

  /// For a direct message: the event, still encrypted, as NIP-01 JSON.
  final Map<String, Object?>? event;

  /// A device of the key said its user saw it.
  final bool seen;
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
    this.articles,
    this.lives,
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
        articles: switch (json['articles']) {
          final bool articles => articles,
          _ => null,
        },
        lives: switch (json['lives']) {
          final bool lives => lives,
          _ => null,
        },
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

  /// The articles of the accounts the key follows (docs/protocol.md,
  /// section 13). Null from a server that does not watch them yet.
  final bool? articles;

  /// The lives of the accounts the key follows (docs/protocol.md,
  /// section 14). Null from a server that does not watch them yet.
  final bool? lives;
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
    bool? articles,
    bool? lives,
    Senders? senders,
    int? maxPTags,
  }) => KeySettings(
    replies: replies ?? this.replies,
    mentions: mentions ?? this.mentions,
    reactions: reactions ?? this.reactions,
    reposts: reposts ?? this.reposts,
    zaps: zaps ?? this.zaps,
    directMessages: directMessages ?? this.directMessages,
    articles: articles ?? this.articles,
    lives: lives ?? this.lives,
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
    'articles': ?articles,
    'lives': ?lives,
    'senders': senders.name,
    'max_p_tags': maxPTags,
  };
}

/// What a key lets through among the direct messages a device decrypts,
/// whose senders the server cannot see (docs/protocol.md, section 4).
class SenderFilter {
  SenderFilter({
    required this.senders,
    this.allowed,
    this.muted = const {},
    this.etag,
  });

  factory SenderFilter.fromJson(Map<String, Object?> json, {String? etag}) =>
      switch (json) {
        {'senders': String senders, 'muted': List<Object?> muted}
            when muted.every((key) => key is String) =>
          SenderFilter(
            senders: Senders.values.firstWhere(
              (value) => value.name == senders,
              orElse: () => throw FormatException('unknown senders $senders'),
            ),
            allowed: switch (json['allowed']) {
              null => null,
              String allowed => base64.decode(allowed),
              _ => throw const FormatException('allowed has the wrong type'),
            },
            muted: Set.unmodifiable(muted.cast<String>()),
            etag: switch (json['etag']) {
              String stored => stored,
              _ => etag,
            },
          ),
        _ => throw const FormatException('invalid sender filter'),
      };

  /// Bytes kept of each key in [allowed].
  static const prefixBytes = 8;

  final Senders senders;

  /// The first [prefixBytes] of each key that passes [senders], sorted, end
  /// to end. Null when everyone passes.
  final Uint8List? allowed;

  /// In hex.
  final Set<String> muted;

  /// Sent back with the next request, which the server answers with nothing
  /// while the filter has not changed.
  final String? etag;

  /// Whether a direct message of [sender] shows, by the [senders] setting
  /// too when [bySenders].
  bool lets(String sender, {bool bySenders = true}) =>
      !muted.contains(sender) && (!bySenders || _allows(sender));

  bool _allows(String sender) {
    final allowed = this.allowed;
    if (allowed == null) return true;
    final prefix = _prefixOf(sender);
    if (prefix == null) return false;
    var low = 0;
    var high = allowed.length ~/ prefixBytes - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      final order = _compare(allowed, middle * prefixBytes, prefix);
      if (order == 0) return true;
      if (order < 0) {
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return false;
  }

  static List<int>? _prefixOf(String key) {
    if (key.length < prefixBytes * 2) return null;
    final bytes = <int>[];
    for (var i = 0; i < prefixBytes; i++) {
      final byte = int.tryParse(key.substring(i * 2, i * 2 + 2), radix: 16);
      if (byte == null) return null;
      bytes.add(byte);
    }
    return bytes;
  }

  static int _compare(Uint8List allowed, int start, List<int> prefix) {
    for (var i = 0; i < prefixBytes; i++) {
      final order = allowed[start + i] - prefix[i];
      if (order != 0) return order;
    }
    return 0;
  }

  Map<String, Object?> toJson() => {
    'senders': senders.name,
    'allowed': allowed == null ? null : base64.encode(allowed!),
    'muted': muted.toList(),
    'etag': ?etag,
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

/// A key's way into Cladonia, as its session sees it (docs/protocol.md,
/// section 9).
class Membership {
  const Membership({
    required this.member,
    this.invitations = const [],
    this.request,
    this.pendingRequests,
  });

  factory Membership.fromJson(Map<String, Object?> json) => Membership(
    member: json['account'] != null,
    pendingRequests: switch (json['operator']) {
      {'pending_requests': int count} => count,
      _ => null,
    },
    invitations: [
      for (final invitation in switch (json['invitations']) {
        List<Object?> list => list,
        _ => const <Object?>[],
      })
        if (invitation case Map<String, Object?> invitation)
          Invitation.fromJson(invitation),
    ],
    request: switch (json['request']) {
      Map<String, Object?> request => AccessRequest.fromJson(request),
      _ => null,
    },
  );

  /// Whether the key has an account, open or closed.
  final bool member;
  final List<Invitation> invitations;

  /// The latest access request of a key without an account.
  final AccessRequest? request;

  /// For a key the server names as its operator: how many access requests
  /// wait for an answer.
  final int? pendingRequests;

  bool get operator => pendingRequests != null;
}

class Invitation {
  const Invitation({
    required this.account,
    required this.sponsor,
    required this.createdAt,
  });

  factory Invitation.fromJson(Map<String, Object?> json) => switch (json) {
    {'account': int account, 'sponsor': String sponsor, 'created_at': int at} =>
      Invitation(account: account, sponsor: sponsor, createdAt: _time(at)),
    _ => throw const FormatException('invalid invitation'),
  };

  /// The sponsoring account, which names the invitation in its routes.
  final int account;

  /// The sponsor's key, in hex.
  final String sponsor;
  final DateTime createdAt;
}

enum RequestState { pending, accepted, refused, withdrawn, superseded }

class AccessRequest {
  const AccessRequest({
    required this.state,
    required this.message,
    required this.createdAt,
    this.decidedAt,
    this.againFrom,
  });

  factory AccessRequest.fromJson(Map<String, Object?> json) => switch (json) {
    {'state': String state, 'message': String message, 'created_at': int at} =>
      AccessRequest(
        state: RequestState.values.firstWhere(
          (value) => value.name == state,
          orElse: () => throw FormatException('unknown request state $state'),
        ),
        message: message,
        createdAt: _time(at),
        decidedAt: switch (json['decided_at']) {
          int at => _time(at),
          _ => null,
        },
        againFrom: switch (json['again_from']) {
          int at => _time(at),
          _ => null,
        },
      ),
    _ => throw const FormatException('invalid access request'),
  };

  final RequestState state;
  final String message;
  final DateTime createdAt;
  final DateTime? decidedAt;

  /// For a refused request: when the key can ask again.
  final DateTime? againFrom;

  /// Whether the key may send a new request at [now].
  bool allowsAnother(DateTime now) => switch (state) {
    RequestState.pending => false,
    RequestState.refused => againFrom == null || !now.isBefore(againFrom!),
    _ => true,
  };
}

/// The access requests an operator answers (docs/protocol.md, section 10).
class OperatorRequests {
  const OperatorRequests({required this.pending, required this.decided});

  factory OperatorRequests.fromJson(Map<String, Object?> json) =>
      OperatorRequests(
        pending: _requestRows(json['pending']),
        decided: _requestRows(json['decided']),
      );

  /// Oldest first.
  final List<RequestRow> pending;

  /// The latest ones, newest first.
  final List<RequestRow> decided;
}

List<RequestRow> _requestRows(Object? json) => switch (json) {
  List<Object?> rows => [
    for (final row in rows)
      if (row case Map<String, Object?> row) RequestRow.fromJson(row),
  ],
  _ => throw const FormatException('expected a list of access requests'),
};

/// An access request as an operator sees it.
class RequestRow {
  const RequestRow({
    required this.id,
    required this.pubkey,
    required this.message,
    required this.state,
    required this.createdAt,
    this.decidedAt,
  });

  factory RequestRow.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'id': int id,
      'pubkey': String pubkey,
      'message': String message,
      'state': String state,
      'created_at': int at,
    } =>
      RequestRow(
        id: id,
        pubkey: pubkey,
        message: message,
        state: RequestState.values.firstWhere(
          (value) => value.name == state,
          orElse: () => throw FormatException('unknown request state $state'),
        ),
        createdAt: _time(at),
        decidedAt: switch (json['decided_at']) {
          int at => _time(at),
          _ => null,
        },
      ),
    _ => throw const FormatException('invalid access request'),
  };

  final int id;

  /// The key that asks, in hex.
  final String pubkey;
  final String message;
  final RequestState state;
  final DateTime createdAt;
  final DateTime? decidedAt;
}

DateTime _time(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
