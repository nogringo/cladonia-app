import '../protocol/models.dart';
import '../protocol/payload.dart';

/// What a notification offers to mute (app.md, section 4.2): the sender and
/// the thread of an event, the sender of a direct message once known, the
/// author of an article, the host of a live. A bridge signs the email from
/// outside Nostr, so muting it would mute them all.
List<MuteKind> mutesOffered(Payload payload) => switch (payload.type) {
  PayloadType.reply ||
  PayloadType.mention ||
  PayloadType.reaction ||
  PayloadType.repost ||
  PayloadType.zap => [
    for (final kind in MuteKind.values)
      if (muteTarget(payload, kind) != null) kind,
  ],
  PayloadType.dm ||
  PayloadType.dmReaction ||
  PayloadType.article ||
  PayloadType.live when payload.author != null => [MuteKind.account],
  PayloadType.mail when payload.author != null && payload.address == null => [
    MuteKind.account,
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
