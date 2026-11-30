import 'dart:convert';

enum PayloadType {
  mention,
  reply,
  reaction,
  repost,
  zap,
  dm,
  summary,
  test,

  /// Joining (docs/protocol.md, section 9), for a key without an account.
  invitation,
  welcome,
  refusal,

  /// A type this version of the app does not know yet.
  unknown;

  static PayloadType parse(String name) => PayloadType.values.firstWhere(
    (type) => type.name == name,
    orElse: () => PayloadType.unknown,
  );

  bool get isJoining =>
      this == invitation || this == welcome || this == refusal;
}

/// What a device decrypts, or reads from its history (docs/protocol.md,
/// section 5). A later version keeps these fields, so the app shows what it
/// understands.
class Payload {
  const Payload({
    required this.version,
    required this.keys,
    required this.type,
    required this.at,
    this.id,
    this.thread,
    this.author,
    this.name,
    this.picture,
    this.content,
    this.amountMsat,
    this.link,
    this.count,
  });

  factory Payload.fromJson(Map<String, Object?> json) {
    if (json
        case {
          'v': int version,
          'keys': List<Object?> keys,
          'type': String type,
          'at': int at,
        }
        when keys.every((key) => key is String)) {
      return Payload(
        version: version,
        keys: List.unmodifiable(keys.cast<String>()),
        type: PayloadType.parse(type),
        at: DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true),
        id: _optional(json, 'id'),
        thread: _optional(json, 'thread'),
        author: _optional(json, 'author'),
        name: _optional(json, 'name'),
        picture: _optional(json, 'picture'),
        content: _optional(json, 'content'),
        amountMsat: _optional(json, 'amount_msat'),
        link: _optional(json, 'link'),
        count: _optional(json, 'count'),
      );
    }
    throw const FormatException('not a notification payload');
  }

  factory Payload.decode(List<int> bytes) {
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, Object?>) {
      throw const FormatException('not a notification payload');
    }
    return Payload.fromJson(json);
  }

  final int version;

  /// The device's keys this notification concerns, in hex.
  final List<String> keys;
  final PayloadType type;

  /// When the event reached Cladonia.
  final DateTime at;

  /// The event id, or the gift wrap's id for a direct message.
  final String? id;

  /// The id of the thread's root.
  final String? thread;
  final String? author;
  final String? name;
  final String? picture;
  final String? content;
  final int? amountMsat;

  /// A `nostr:` link (NIP-21) that opens the event in a client.
  final String? link;

  /// For a summary: how many notifications were held back.
  final int? count;

  Map<String, Object?> toJson() => {
    'v': version,
    'keys': keys,
    'type': type.name,
    'at': at.millisecondsSinceEpoch ~/ 1000,
    'id': ?id,
    'thread': ?thread,
    'author': ?author,
    'name': ?name,
    'picture': ?picture,
    'content': ?content,
    'amount_msat': ?amountMsat,
    'link': ?link,
    'count': ?count,
  };

  Payload copyWith({List<String>? keys, PayloadType? type}) => Payload(
    version: version,
    keys: keys ?? this.keys,
    type: type ?? this.type,
    at: at,
    id: id,
    thread: thread,
    author: author,
    name: name,
    picture: picture,
    content: content,
    amountMsat: amountMsat,
    link: link,
    count: count,
  );
}

T? _optional<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null || value is T) return value as T?;
  throw FormatException('$key has the wrong type');
}
