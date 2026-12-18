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

/// An article (NIP-23), which a link names by its address: an edit replaces
/// the event, and keeps the address.
class ArticleRef {
  ArticleRef._(this.naddr);

  /// Null for a link that is not an naddr, with or without its `nostr:`
  /// prefix.
  static ArticleRef? parse(String link) => switch (Naddr.tryDecode(link)) {
    final naddr? => ArticleRef._(naddr.encode()),
    null => null,
  };

  /// With the relay hints of the original link.
  final String naddr;

  String get uri => 'nostr:$naddr';

  String fill(String format) => format.replaceAll(articlePlaceholder, naddr);
}

/// What an article's link format holds in place of the article.
const articlePlaceholder = '{naddr}';
