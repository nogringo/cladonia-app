import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';

import '../device/device_service.dart';
import '../login/key_login.dart';
import '../profiles/profile.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';

enum PublishFailure {
  /// None of the event's keys is logged in on this device.
  noLogin,

  /// The signer refused, or did not answer.
  signer,

  /// The server's relay did not take it.
  relay,
}

class PublishException implements Exception {
  const PublishException(this.failure);

  final PublishFailure failure;

  @override
  String toString() => 'PublishException(${failure.name})';
}

/// A gift wrap this device decrypted: its recipient deletes it (NIP-59). A
/// kind 4 belongs to its author (NIP-09): its recipient only removes it.
bool canDelete(Payload payload) => payload.wrapped && payload.id != null;

/// An event that tags its keys, which they take out of their inboxes on the
/// server, whoever wrote it.
bool canRemove(Payload payload) =>
    payload.id != null &&
    switch (payload.type) {
      PayloadType.reply ||
      PayloadType.mention ||
      PayloadType.reaction ||
      PayloadType.repost ||
      PayloadType.zap => true,
      PayloadType.dm => payload.legacy,
      _ => false,
    };

/// A report names the event and its author (NIP-56). A zap receipt is signed
/// by the zapped key's LNURL server, not by the zapper it names.
bool canReportSpam(Payload payload) =>
    canRemove(payload) &&
    payload.type != PayloadType.zap &&
    payload.author != null;

/// What this device signs about an event that reached its keys.
abstract interface class Moderation {
  /// Deletes a gift wrap. Throws a [PublishException].
  Future<void> delete(Payload payload);

  /// Takes an event out of the inboxes of its keys on the server. Throws a
  /// [PublishException].
  Future<void> remove(Payload payload);

  /// Removes an event that [canReportSpam] accepts, mutes its author and
  /// reports it as spam. Throws a [PublishException], or what a failed mute
  /// throws.
  Future<void> reportSpam(Payload payload);
}

/// Signs with the logins of the event's keys, and publishes on the server's
/// relay, which must take each request, authenticating there (NIP-42).
class RelayModeration implements Moderation {
  RelayModeration({
    required this._device,
    required this._signerOf,
    required RelayManager relays,
    this._relayOf = _serverRelay,
    this._indexers = profileRelays,
    this.timeout = const Duration(seconds: 10),
    this.lookupWait = const Duration(seconds: 3),
  }) : _reqs = RelayReqs(
         relayManager: relays,
         eventVerifier: const Bip340EventVerifier(),
       ),
       _publishes = RelayPublishes(relayManager: relays);

  final DeviceService _device;
  final NostrSigner Function(KeyLogin login) _signerOf;
  final RelayReqs _reqs;
  final RelayPublishes _publishes;

  /// The relay of the server at an origin.
  final RelayUrl Function(Uri origin) _relayOf;

  /// Where the key's NIP-17 and NIP-65 lists are looked up, besides the
  /// server's relay.
  final List<String> _indexers;

  /// For each signature, and for the relays' answers.
  final Duration timeout;

  /// For the key's relay lists.
  final Duration lookupWait;

  static const _deletion = 5;
  static const _report = 1984;
  static const _giftWrap = '1059';

  /// A kind 5 signed by the key in the wrap's `p` tag, naming the wrap's id,
  /// the only id a relay holds. It also goes to the key's NIP-17 relays (kind
  /// 10050), where the sender may have left the same wrap.
  @override
  Future<void> delete(Payload payload) async {
    final (:home, :id, :logins) = await _signingFor(payload);
    final login = logins.first;
    await _withSigners([login], (signers) async {
      await _publish(
        signers[login.pubkey]!,
        _request(login.pubkey, _deletion, [
          ['e', id],
          ['k', _giftWrap],
        ]),
        home: home,
        elsewhere: () => _dmRelays(home, login.pubkey),
      );
    });
    await _device.markDeleted(id);
  }

  @override
  Future<void> remove(Payload payload) async {
    final (:home, :id, :logins) = await _signingFor(payload);
    await _withSigners(logins, (signers) => _removeWith(signers, home, id));
  }

  /// The report goes to the server's relay, whose moderators read it, and to
  /// the reporter's write relays (NIP-65), where clients look for it.
  @override
  Future<void> reportSpam(Payload payload) async {
    final author = payload.author!;
    final (:home, :id, :logins) = await _signingFor(payload);
    final reporter = logins.first.pubkey;
    await _withSigners(logins, (signers) async {
      await _removeWith(signers, home, id);
      await _device.mute(payload.keys, MuteKind.account, author);
      await _publish(
        signers[reporter]!,
        _request(reporter, _report, [
          ['e', id, 'spam'],
          ['p', author],
        ]),
        home: home,
        elsewhere: () => _writeRelays(home, reporter),
      );
    });
  }

  /// A kind 5 that a key writes on its own path takes out events that others
  /// wrote. Unlike the inbox path, that path cannot be turned off
  /// (protocol.md, section 11).
  Future<void> _removeWith(
    Map<String, NostrSigner> signers,
    RelayUrl home,
    String id,
  ) async {
    for (final MapEntry(key: pubkey, value: signer) in signers.entries) {
      await _publish(
        signer,
        _request(pubkey, _deletion, [
          ['e', id],
        ]),
        home: RelayUrl.parse('$home/${npubOf(pubkey)}'),
      );
    }
    await _device.markDeleted(id);
  }

  Future<({RelayUrl home, String id, List<KeyLogin> logins})> _signingFor(
    Payload payload,
  ) async {
    final id = payload.id;
    final pairing = await _device.pairing();
    final stored = await _device.logins();
    final logins = [for (final key in payload.keys) ?stored[key]?.login];
    if (id == null || pairing == null || logins.isEmpty) {
      throw const PublishException(PublishFailure.noLogin);
    }
    return (home: _relayOf(pairing.origin), id: id, logins: logins);
  }

  Future<void> _withSigners(
    List<KeyLogin> logins,
    Future<void> Function(Map<String, NostrSigner> signers) action,
  ) async {
    final signers = {
      for (final login in logins) login.pubkey: _signerOf(login),
    };
    try {
      await action(signers);
    } finally {
      for (final signer in signers.values) {
        unawaited(signer.dispose());
      }
    }
  }

  static Nip01Event _request(
    String pubkey,
    int kind,
    List<List<String>> tags,
  ) => Nip01Event(pubkey: pubkey, kind: kind, tags: tags, content: '');

  /// Signs [event], publishes it on [home], which must take it, and on the
  /// relays [elsewhere] looks up, as far as they do.
  Future<void> _publish(
    NostrSigner signer,
    Nip01Event event, {
    required RelayUrl home,
    Future<List<RelayUrl>> Function()? elsewhere,
  }) async {
    final lookup = elsewhere?.call();
    final Nip01Event signed;
    try {
      signed = await signer.sign(event).timeout(timeout);
    } on Exception {
      // Its relays may be gone by the time it ends.
      lookup?.ignore();
      throw const PublishException(PublishFailure.signer);
    }
    final atHome = _publishes
        .publish(
          signed,
          relays: [home],
          auth: AuthPolicy.require(signer),
          timeout: timeout,
        )
        .done;
    final others = [
      for (final url in await lookup ?? const <RelayUrl>[])
        if (url != home) url,
    ];
    final there = others.isEmpty
        ? Future<void>.value()
        : _publishes
              .publish(
                signed,
                relays: others,
                auth: AuthPolicy.allow(signer),
                timeout: timeout,
              )
              .done
              .then((_) {});
    final outcomes = await atHome.timeout(
      timeout * 3,
      onTimeout: () => const {},
    );
    // The signer answers their authentication until they are done.
    await there.timeout(timeout * 3, onTimeout: () {});
    if (outcomes[home]?.accepted != true) {
      throw const PublishException(PublishFailure.relay);
    }
  }

  List<RelayUrl> _known(RelayUrl home) => [
    home,
    for (final url in _indexers) ?RelayUrl.tryParse(url),
  ];

  Nip65Fetcher _nip65(List<RelayUrl> relays) =>
      Nip65Fetcher(reqs: _reqs, relays: relays, timeout: lookupWait);

  Future<List<RelayUrl>> _dmRelays(RelayUrl home, String pubkey) {
    final known = _known(home);
    final fetcher = DmRelaysFetcher(
      reqs: _reqs,
      relays: known,
      timeout: lookupWait,
      nip65Fetcher: _nip65(known),
    );
    return _newest(fetcher.watch(pubkey), dmRelaysOf);
  }

  Future<List<RelayUrl>> _writeRelays(RelayUrl home, String pubkey) =>
      _newest(_nip65(_known(home)).watch(pubkey), writeRelaysOf);

  /// The relays of the newest list found within [lookupWait].
  Future<List<RelayUrl>> _newest(
    Stream<Nip01Event> lists,
    List<RelayUrl> Function(Nip01Event list) relaysOf,
  ) async {
    Nip01Event? newest;
    try {
      await lists
          .forEach((list) => newest = list)
          .timeout(lookupWait, onTimeout: () {});
    } on Exception {
      // What was found serves.
    }
    return switch (newest) {
      final list? => relaysOf(list),
      null => const [],
    };
  }
}

RelayUrl _serverRelay(Uri origin) =>
    RelayUrl.parse(ServerAddresses.of(origin).relay.toString());
