import 'package:dostr_nip19/dostr_nip19.dart';

/// An event, in each form a client's link may name it.
class EventRef {
  EventRef._(this.hex, this.nevent);

  /// Null for a link that is not a note or an nevent, with or without its
  /// `nostr:` prefix.
  static EventRef? parse(String link) => switch (Nip19Entity.tryDecode(link)) {
    final Nevent nevent => EventRef._(nevent.eventId, nevent.encode()),
    final Note note => EventRef._(
      note.eventId,
      Nevent(eventId: note.eventId).encode(),
    ),
    _ => null,
  };

  final String hex;

  /// With the relay hint and author of the original link, when it had them.
  final String nevent;

  String get note => Note(hex).encode();

  String get uri => 'nostr:$nevent';

  String fill(String format) => format
      .replaceAll('{nevent}', nevent)
      .replaceAll('{note}', note)
      .replaceAll('{hex}', hex);
}
