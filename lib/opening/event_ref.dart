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

/// An article (NIP-23) or a live (NIP-53), which a link names by its address:
/// an edit replaces the event, and keeps the address.
class AddressRef {
  AddressRef._(this.naddr, {required this.isLive});

  /// Null for a link that is not an naddr, with or without its `nostr:`
  /// prefix.
  static AddressRef? parse(String link) => switch (Naddr.tryDecode(link)) {
    final naddr? => AddressRef._(
      naddr.encode(),
      isLive: naddr.kind == _liveKind,
    ),
    null => null,
  };

  /// With the relay hints of the original link.
  final String naddr;
  final bool isLive;

  String get uri => 'nostr:$naddr';

  String fill(String format) => format.replaceAll(addressPlaceholder, naddr);
}

const _liveKind = 30311;

/// What the link format of an article or a live holds in its place.
const addressPlaceholder = '{naddr}';
