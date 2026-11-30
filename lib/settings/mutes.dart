import '../protocol/models.dart';
import '../protocol/payload.dart';

/// What a notification offers to mute: the sender and the thread of an event,
/// but nothing for a direct message (app.md, section 4.2).
List<MuteKind> mutesOffered(Payload payload) => switch (payload.type) {
  PayloadType.reply ||
  PayloadType.mention ||
  PayloadType.reaction ||
  PayloadType.repost ||
  PayloadType.zap => [
    for (final kind in MuteKind.values)
      if (muteTarget(payload, kind) != null) kind,
  ],
  _ => const [],
};

/// The key or the thread's root that a mute of [kind] names, in hex.
String? muteTarget(Payload payload, MuteKind kind) => switch (kind) {
  MuteKind.account => payload.author,
  MuteKind.thread => payload.thread,
};

/// What the notification of a thread offers, its events newest first: what
/// each of them offers, naming the same key or thread.
List<MuteKind> mutesOfferedFor(List<Payload> events) {
  final newest = events.first;
  return [
    for (final kind in mutesOffered(newest))
      if (events.every(
        (event) =>
            mutesOffered(event).contains(kind) &&
            muteTarget(event, kind) == muteTarget(newest, kind),
      ))
        kind,
  ];
}
