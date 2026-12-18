import '../device/device_service.dart';
import '../protocol/payload.dart';
import 'seen.dart';

/// Where a notification goes (app.md, section 4.2): under its account, in
/// the one notification of its thread or conversation.
String conversationOf(Payload payload) {
  final account = payload.keys.firstOrNull ?? '';
  final at = payload.at.millisecondsSinceEpoch;
  return switch (payload) {
    Payload(type: PayloadType.mail, :final address, :final author) =>
      '$account mail ${address ?? author ?? ''}',
    Payload(type: PayloadType.dmReaction, :final participants) =>
      '$account dm-reaction ${participants?.join(' ') ?? ''}',
    Payload(type: PayloadType.dm, :final participants?) =>
      '$account dm ${participants.join(' ')}',
    // A gift wrap the device could not read hides its sender: its account's
    // unread private messages are one conversation.
    Payload(type: PayloadType.dm, :final author) =>
      '$account dm ${author ?? ''}',
    Payload(type: PayloadType.summary || PayloadType.test) =>
      '${payload.type.name} $at',
    Payload(:final thread?) => '$account thread $thread',
    _ => '$account event ${payload.id ?? at}',
  };
}

int notificationIdOf(String conversation) => conversation.hashCode & 0x7fffffff;

/// The events a notification stands for, newest first.
class Conversation {
  const Conversation({required this.events, required this.count});

  factory Conversation.fromJson(Map<String, Object?> json) => switch (json) {
    {'events': List<Object?> events, 'count': int count} => Conversation(
      events: [
        for (final event in events)
          Payload.fromJson(event! as Map<String, Object?>),
      ],
      count: count,
    ),
    _ => throw const FormatException('invalid conversation'),
  };

  static const empty = Conversation(events: [], count: 0);

  /// What a notification lists.
  static const kept = 5;

  final List<Payload> events;

  /// Every event since the notification appeared, [events] or not.
  final int count;

  Payload get newest => events.first;

  /// The same event twice replaces itself.
  Conversation add(Payload payload) {
    final others = [
      for (final event in events)
        if (event.id == null || event.id != payload.id) event,
    ];
    return Conversation(
      events: [payload, ...others.take(kept - 1)],
      count: others.length == events.length ? count + 1 : count,
    );
  }

  Map<String, Object?> toJson() => {
    'events': [for (final event in events) event.toJson()],
    'count': count,
  };
}

/// The conversations whose notification is still on the screen.
class Conversations {
  Conversations(this._device);

  final DeviceService _device;

  /// Adds [payload] to its conversation, which starts again once its
  /// notification is gone. [shown] holds the ids of the notifications on the
  /// screen; the others are forgotten.
  Future<Conversation> add(Payload payload, {required Set<int> shown}) async {
    final key = conversationOf(payload);
    final kept = <String, Conversation>{};
    for (final MapEntry(key: other, :value)
        in (await _device.conversations()).entries) {
      if (!shown.contains(notificationIdOf(other))) continue;
      try {
        kept[other] = Conversation.fromJson(value! as Map<String, Object?>);
      } on Object {
        // Written by another version: forgotten.
      }
    }
    final conversation = (kept[key] ?? Conversation.empty).add(payload);
    kept[key] = conversation;
    await _device.saveConversations({
      for (final MapEntry(:key, :value) in kept.entries) key: value.toJson(),
    });
    return conversation;
  }

  /// The ids of the notifications, among those [shown] on the screen, whose
  /// every event the user [seen] on another device. Their conversations are
  /// forgotten: one that holds an event not seen yet stays whole.
  Future<Set<int>> seenElsewhere(Seen seen, {required Set<int> shown}) async {
    final kept = <String, Object?>{};
    final gone = <int>{};
    for (final MapEntry(:key, :value)
        in (await _device.conversations()).entries) {
      final id = notificationIdOf(key);
      if (shown.contains(id) && _allSeen(value, seen)) {
        gone.add(id);
      } else {
        kept[key] = value;
      }
    }
    if (gone.isNotEmpty) await _device.saveConversations(kept);
    return gone;
  }

  bool _allSeen(Object? stored, Seen seen) {
    try {
      final events = Conversation.fromJson(stored! as Map<String, Object?>)
          .events;
      return events.isNotEmpty && events.every(seen.covers);
    } on Object {
      return false;
    }
  }
}
