import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';
import 'package:http/http.dart' as http;

import '../login/key_login.dart';
import '../login/signer_wait.dart';
import '../messages/moderation.dart';
import '../profiles/profile.dart';
import '../protocol/server.dart';

/// The lists that bring a key's events to the server: without the server in
/// them, little of what is addressed to the key reaches it (app.md,
/// section 4.6).
enum RelayListKind {
  /// NIP-65: where others write what is addressed to the key.
  relays(10002),

  /// NIP-17: where others send its private messages.
  dm(10050);

  const RelayListKind(this.kind);

  final int kind;
}

/// The server's relays for a key.
class KeyRelays {
  KeyRelays(this.root, String pubkey)
    : inbox = RelayUrl.parse('$root/${npubOf(pubkey)}/inbox'),
      dm = RelayUrl.parse('$root/dm');

  final RelayUrl root;
  final RelayUrl inbox;
  final RelayUrl dm;
}

/// Whether [list] sends what [kind] carries to the server: a read relay of a
/// kind 10002, or a relay of a kind 10050, that the server takes them on.
bool namesServer(RelayListKind kind, Nip01Event list, KeyRelays relays) {
  final inbox = [relays.inbox, relays.root];
  return switch (kind) {
    RelayListKind.relays => readRelaysOf(list).any(inbox.contains),
    RelayListKind.dm => dmRelaysOf(list).any([relays.dm, ...inbox].contains),
  };
}

/// [current] with [relay] added, unsigned: as a read relay of a kind 10002,
/// or as a relay of a kind 10050. Every other tag is kept as it is.
Nip01Event withRelay(
  RelayListKind kind,
  Nip01Event? current,
  String pubkey,
  RelayUrl relay, {
  DateTime? now,
}) {
  final tags = [
    ...?current?.tags.map((tag) => [...tag]),
  ];
  switch (kind) {
    case RelayListKind.dm:
      tags.add(['relay', relay]);
    case RelayListKind.relays:
      final same = tags.indexWhere(
        (tag) =>
            tag.length > 1 &&
            tag[0] == 'r' &&
            RelayUrl.tryParse(tag[1]) == relay,
      );
      if (same < 0) {
        tags.add(['r', relay, 'read']);
      } else {
        // Already there as a write relay: it becomes a relay for both.
        tags[same] = ['r', relay];
      }
  }
  final seconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final after = (current?.createdAt ?? 0) + 1;
  return Nip01Event(
    pubkey: pubkey,
    kind: kind.kind,
    tags: tags,
    content: current?.content ?? '',
    createdAt: seconds > after ? seconds : after,
  );
}

/// A relay a list names, and how a kind 10002 marks it.
typedef ListedRelay = ({RelayUrl url, String? marker});

List<ListedRelay> listedRelays(Nip01Event list) {
  final name = list.kind == RelayListKind.dm.kind ? 'relay' : 'r';
  return [
    for (final tag in list.tags)
      if (tag.length > 1 && tag[0] == name)
        if (RelayUrl.tryParse(tag[1]) case final url?)
          (url: url, marker: name == 'r' && tag.length > 2 ? tag[2] : null),
  ];
}

/// A list to sign so that it names the server, and the one it replaces.
class ListDraft {
  const ListDraft({
    required this.kind,
    required this.current,
    required this.list,
  });

  final RelayListKind kind;

  /// Null when the relays answered and none holds a list.
  final Nip01Event? current;
  final Nip01Event list;

  /// The relays [list] adds to [current].
  Set<RelayUrl> get added {
    final before = {
      if (current case final current?)
        for (final relay in listedRelays(current)) relay.url,
    };
    return {
      for (final relay in listedRelays(list))
        if (!before.contains(relay.url)) relay.url,
    };
  }
}

/// Where the lists of a key stand.
abstract interface class RelayLists {
  /// The lists of [pubkey] that do not name the server at [origin], each with
  /// the server added. A list no relay answered for is left out: it could
  /// replace one that was not seen.
  Future<List<ListDraft>> missing(Uri origin, String pubkey);

  /// Signs [draft] with [login] and publishes it on the server's relay,
  /// where lists are looked up, and on [writeRelays]. The signer has until
  /// the user gives up on [wait], and a few seconds without one. Throws a
  /// [PublishException].
  Future<Nip01Event> publish(
    Uri origin,
    KeyLogin login,
    ListDraft draft, {
    List<RelayUrl> writeRelays = const [],
    SignerWait? wait,
  });
}

class OutboxRelayLists implements RelayLists {
  OutboxRelayLists({
    required RelayManager relays,
    required this._signerOf,
    required this._client,
    this._relayOf = _serverRelay,
    this._indexers = profileRelays,
    this.timeout = const Duration(seconds: 10),
    this.lookupWait = const Duration(seconds: 4),
  }) : _reqs = RelayReqs(
         relayManager: relays,
         eventVerifier: const Bip340EventVerifier(),
       ),
       _publishes = RelayPublishes(relayManager: relays);

  final NostrSigner Function(KeyLogin login) _signerOf;
  final http.Client _client;
  final RelayReqs _reqs;
  final RelayPublishes _publishes;
  final RelayUrl Function(Uri origin) _relayOf;
  final List<String> _indexers;

  /// For the relays' answers, and for a signature nobody can give up on.
  final Duration timeout;
  final Duration lookupWait;

  List<RelayUrl> _known(RelayUrl home) => [
    home,
    for (final url in _indexers) ?RelayUrl.tryParse(url),
  ];

  @override
  Future<List<ListDraft>> missing(Uri origin, String pubkey) async {
    final relays = KeyRelays(_relayOf(origin), pubkey);
    final known = _known(relays.root);
    // New fetchers each time: a lookup they finished would be reused.
    final nip65 = Nip65Fetcher(reqs: _reqs, relays: known, timeout: lookupWait);
    final dm = DmRelaysFetcher(
      reqs: _reqs,
      relays: known,
      timeout: lookupWait,
      nip65Fetcher: nip65,
    );
    final (relayList, dmList) = await (
      nip65.lookup(pubkey),
      dm.lookup(pubkey),
    ).wait;
    final found = {RelayListKind.relays: relayList, RelayListKind.dm: dmList};
    RelayUrl? inbox;
    final drafts = <ListDraft>[];
    for (final MapEntry(key: kind, value: lookup) in found.entries) {
      if (lookup is EventUnavailable) continue;
      final current = switch (lookup) {
        EventFound(:final event) => event,
        _ => null,
      };
      if (current != null && namesServer(kind, current, relays)) continue;
      final relay = switch (kind) {
        RelayListKind.dm => relays.dm,
        RelayListKind.relays => inbox ??= await _inbox(relays),
      };
      drafts.add(
        ListDraft(
          kind: kind,
          current: current,
          list: withRelay(kind, current, pubkey, relay),
        ),
      );
    }
    return drafts;
  }

  /// The key's inbox path while it is on, which its NIP-11 document tells,
  /// and the root otherwise: it takes what is addressed to the key too.
  Future<RelayUrl> _inbox(KeyRelays relays) async {
    final address = Uri.parse(relays.inbox);
    try {
      final response = await _client
          .get(
            address.replace(scheme: address.scheme == 'wss' ? 'https' : 'http'),
            headers: const {'accept': 'application/nostr+json'},
          )
          .timeout(lookupWait);
      return response.statusCode == 200 ? relays.inbox : relays.root;
    } on Exception {
      return relays.root;
    }
  }

  @override
  Future<Nip01Event> publish(
    Uri origin,
    KeyLogin login,
    ListDraft draft, {
    List<RelayUrl> writeRelays = const [],
    SignerWait? wait,
  }) async {
    if (wait?.isCancelled ?? false) {
      throw const PublishException(PublishFailure.signer);
    }
    final home = _relayOf(origin);
    final signer = _signerOf(login);
    wait?.follow(signer);
    try {
      final Nip01Event signed;
      try {
        signed = await patiently(
          signer.sign(draft.list),
          wait: wait,
          limit: timeout,
        );
      } on Exception {
        throw const PublishException(PublishFailure.signer);
      }
      final publish = _publishes.publish(
        signed,
        relays: {..._known(home), ...writeRelays},
        auth: AuthPolicy.allow(signer),
        timeout: timeout,
      );
      final outcomes = await patiently(
        publish.done,
        wait: wait,
        limit: timeout * 3,
        otherwise: () => publish.outcomes,
      );
      if (!outcomes.values.any((outcome) => outcome.accepted)) {
        throw const PublishException(PublishFailure.relay);
      }
      return signed;
    } finally {
      unawaited(signer.dispose());
    }
  }
}

RelayUrl _serverRelay(Uri origin) =>
    RelayUrl.parse(ServerAddresses.of(origin).relay.toString());
