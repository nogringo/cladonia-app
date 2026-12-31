import 'dart:convert';

/// The newest payload version this app reads, which it tells the server
/// (docs/protocol.md, section 2). Version 2 added [PayloadType.seen], version 3
/// [PayloadType.article], and version 4 [PayloadType.live].
const payloadVersion = 4;

enum PayloadType {
  mention,
  reply,
  reaction,
  repost,
  zap,
  dm,

  /// An email (Nostr Mail): a gift wrap this device decrypted to a kind 1301.
  /// The server sends it as [dm].
  mail,

  /// A reaction (kind 7) in a private conversation (NIP-17), which this device
  /// decrypted. The server sends it as [dm].
  dmReaction,
  summary,
  test,

  /// Joining (docs/protocol.md, section 9), for a key without an account.
  invitation,
  welcome,
  refusal,

  /// An access request, for a key of the server's operator
  /// (docs/protocol.md, section 10).
  request,

  /// An access request from a key that one of this device's members follows,
  /// and can sponsor (docs/protocol.md, section 10).
  vouch,

  /// What the user saw on another device (docs/protocol.md, section 12): it
  /// shows nothing, and takes notifications off the screen.
  seen,

  /// An article (kind 30023) of an account the key follows
  /// (docs/protocol.md, section 13).
  article,

  /// A live (kind 30311) that an account the key follows hosts
  /// (docs/protocol.md, section 14).
  live,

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
    this.title,
    this.content,
    this.emojis,
    this.amountMsat,
    this.link,
    this.count,
    this.ids,
    this.upTo,
    this.participants,
    this.subject,
    this.address,
    this.wrapped = false,
    this.legacy = false,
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
        title: _optional(json, 'title'),
        content: _optional(json, 'content'),
        emojis: switch (json['emojis']) {
          null => null,
          Map<String, Object?> emojis
              when emojis.values.every((url) => url is String) =>
            Map.unmodifiable(emojis.cast<String, String>()),
          _ => throw const FormatException('emojis has the wrong type'),
        },
        amountMsat: _optional(json, 'amount_msat'),
        link: _optional(json, 'link'),
        count: _optional(json, 'count'),
        ids: switch (json['ids']) {
          null => null,
          List<Object?> ids when ids.every((id) => id is String) =>
            List.unmodifiable(ids.cast<String>()),
          _ => throw const FormatException('ids has the wrong type'),
        },
        upTo: switch (_optional<int>(json, 'up_to')) {
          final seconds? => DateTime.fromMillisecondsSinceEpoch(
            seconds * 1000,
            isUtc: true,
          ),
          null => null,
        },
        participants: switch (json['participants']) {
          null => null,
          List<Object?> keys when keys.every((key) => key is String) =>
            List.unmodifiable(keys.cast<String>()),
          _ => throw const FormatException('participants has the wrong type'),
        },
        subject: _optional(json, 'subject'),
        address: _optional(json, 'address'),
        wrapped: json['wrapped'] == true,
        legacy: json['legacy'] == true,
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

  /// Of an article or a live.
  final String? title;

  /// The start of the event. For an article: its summary, or the start of
  /// its Markdown text when it has none. For a live: its summary.
  final String? content;

  /// The image URL of each custom emoji (NIP-30) that [content] names, by
  /// shortcode.
  final Map<String, String>? emojis;
  final int? amountMsat;

  /// A `nostr:` link (NIP-21) that opens the event in a client: an `nevent`,
  /// or the `naddr` of an article or a live.
  final String? link;

  /// For a summary: how many notifications were held back.
  final int? count;

  /// For [PayloadType.seen]: the events seen on another device.
  final List<String>? ids;

  /// For [PayloadType.seen]: everything that arrived up to this time was
  /// seen on another device.
  final DateTime? upTo;

  /// The keys of a direct message's conversation, sorted, once this device
  /// decrypted it. The server never sends it.
  final List<String>? participants;

  /// An email's subject, once this device decrypted it.
  final String? subject;

  /// The sender's address of an email from outside Nostr, which a bridge
  /// signs with its own key.
  final String? address;

  /// A gift wrap this device decrypted, which its recipient can delete
  /// (NIP-59). The server never sends it.
  final bool wrapped;

  /// A kind 4 (NIP-04) this device decrypted, which its recipient can only
  /// take out of their inbox. The server never sends it.
  final bool legacy;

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
    'title': ?title,
    'content': ?content,
    'emojis': ?emojis,
    'amount_msat': ?amountMsat,
    'link': ?link,
    'count': ?count,
    'ids': ?ids,
    if (upTo case final upTo?) 'up_to': upTo.millisecondsSinceEpoch ~/ 1000,
    'participants': ?participants,
    'subject': ?subject,
    'address': ?address,
    if (wrapped) 'wrapped': true,
    if (legacy) 'legacy': true,
  };

  Payload copyWith({
    List<String>? keys,
    PayloadType? type,
    String? author,
    String? name,
    String? picture,
    String? content,
    Map<String, String>? emojis,
    List<String>? participants,
    String? subject,
    String? address,
    bool? wrapped,
    bool? legacy,
  }) => Payload(
    version: version,
    keys: keys ?? this.keys,
    type: type ?? this.type,
    at: at,
    id: id,
    thread: thread,
    author: author ?? this.author,
    name: name ?? this.name,
    picture: picture ?? this.picture,
    title: title,
    content: content ?? this.content,
    emojis: emojis ?? this.emojis,
    amountMsat: amountMsat,
    link: link,
    count: count,
    ids: ids,
    upTo: upTo,
    participants: participants ?? this.participants,
    subject: subject ?? this.subject,
    address: address ?? this.address,
    wrapped: wrapped ?? this.wrapped,
    legacy: legacy ?? this.legacy,
  );
}

T? _optional<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null || value is T) return value as T?;
  throw FormatException('$key has the wrong type');
}
