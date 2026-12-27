import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';

import '../device/device_service.dart';
import '../login/key_login.dart';
import '../login/signer_wait.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';

enum PublishFailure {
  /// None of the event's keys is logged in on this device.
  noLogin,

  /// The signer refused, did not answer, or the user gave up on it.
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

/// What this device does about an event that reached its keys.
///
/// With a [SignerWait], the signer has until the user gives up, which leaves
/// everything as it was before the signature, and only stops waiting for the
/// relays after it. Without one, the signer has a few seconds.
abstract interface class Moderation {
  /// Moves a gift wrap to the trash of its keys on the server, and deletes it
  /// from their other NIP-17 relays. Throws a [PublishException], or an
  /// [ApiException] when the server did not move it.
  Future<void> delete(Payload payload, {SignerWait? wait});

  /// Moves an event out of the inboxes of its keys on the server, into their
  /// trash. Throws an [ApiException].
  Future<void> remove(Payload payload);

  /// Brings back to the inboxes what [delete] or [remove] moved to the trash.
  /// Throws an [ApiException], 409 when an inbox has no room for it.
  Future<void> restore(Payload payload);

  /// Removes an event that [canReportSpam] accepts, mutes its author and
  /// reports it as spam. Throws a [PublishException], or what a failed
  /// removal or mute throws.
  Future<void> reportSpam(Payload payload, {SignerWait? wait});
}

/// Moves events to the trash and back with the device's credential, which
/// needs no signature (protocol.md, section 10). What a login signs goes to
/// the relays: the deletion of a wrap where the server's trash does not
/// reach, and reports.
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

  /// For the relays' answers, and for each signature nobody can give up on.
  final Duration timeout;

  /// For the key's relay lists.
  final Duration lookupWait;

  static const _deletion = 5;
  static const _report = 1984;
  static const _giftWrap = '1059';

  /// A key logged in here also signs a kind 5 naming the wrap's id, the only
  /// id a relay holds, for its NIP-17 relays (kind 10050), where the sender
  /// may have left the same wrap. The server's relay is left out, on every
  /// path: there the kind 5 would delete the wrap for good, past the trash.
  @override
  Future<void> delete(Payload payload, {SignerWait? wait}) async {
    final id = payload.id!;
    final signing = await _signing(payload);
    if (signing == null) {
      await _device.trash(payload.keys, id);
    } else {
      final (:home, :login) = signing;
      await _withSigner(login, wait, (signer) async {
        final lookup = _dmRelays(home, login.pubkey);
        final request = await _sign(
          signer,
          _request(login.pubkey, _deletion, [
            ['e', id],
            ['k', _giftWrap],
          ]),
          lookup,
          wait,
        );
        await _ignoringOnFailure(lookup, _device.trash(payload.keys, id));
        await _publish(
          signer,
          request,
          wait: wait,
          others: [
            for (final url in await lookup)
              if (!_onServer(url, home)) url,
          ],
        );
      });
    }
    await _device.markDeleted(id);
  }

  @override
  Future<void> remove(Payload payload) async {
    final id = payload.id!;
    await _device.trash(payload.keys, id);
    await _device.markDeleted(id);
  }

  @override
  Future<void> restore(Payload payload) async {
    final id = payload.id!;
    await _device.restore(payload.keys, id);
    await _device.unmarkDeleted(id);
  }

  /// The report goes to the server's relay, whose moderators read it, and to
  /// the reporter's write relays (NIP-65), where clients look for it. It is
  /// signed first, so that a refusing signer leaves the event where it was.
  @override
  Future<void> reportSpam(Payload payload, {SignerWait? wait}) async {
    final author = payload.author!;
    final (:home, :login) =
        await _signing(payload) ??
        (throw const PublishException(PublishFailure.noLogin));
    await _withSigner(login, wait, (signer) async {
      final lookup = _writeRelays(home, login.pubkey);
      final report = await _sign(
        signer,
        _request(login.pubkey, _report, [
          ['e', payload.id!, 'spam'],
          ['p', author],
        ]),
        lookup,
        wait,
      );
      await _ignoringOnFailure(lookup, () async {
        await remove(payload);
        await _device.mute(payload.keys, MuteKind.account, author);
      }());
      await _publish(
        signer,
        report,
        wait: wait,
        home: home,
        others: [
          for (final url in await lookup)
            if (url != home) url,
        ],
      );
    });
  }

  /// The server's relay, and the first of the event's keys logged in here.
  Future<({RelayUrl home, KeyLogin login})?> _signing(Payload payload) async {
    final pairing = await _device.pairing();
    final stored = await _device.logins();
    final login = [for (final key in payload.keys) ?stored[key]?.login];
    if (pairing == null || login.isEmpty) return null;
    return (home: _relayOf(pairing.origin), login: login.first);
  }

  Future<void> _withSigner(
    KeyLogin login,
    SignerWait? wait,
    Future<void> Function(NostrSigner signer) action,
  ) async {
    final signer = _signerOf(login);
    wait?.follow(signer);
    try {
      await action(signer);
    } finally {
      unawaited(signer.dispose());
    }
  }

  static Nip01Event _request(
    String pubkey,
    int kind,
    List<List<String>> tags,
  ) => Nip01Event(pubkey: pubkey, kind: kind, tags: tags, content: '');

  /// Signs [event] while [lookup] finds its relays.
  Future<Nip01Event> _sign(
    NostrSigner signer,
    Nip01Event event,
    Future<List<RelayUrl>> lookup,
    SignerWait? wait,
  ) async {
    try {
      return await patiently(signer.sign(event), wait: wait, limit: timeout);
    } on Exception {
      // Its relays may be gone by the time it ends.
      lookup.ignore();
      throw const PublishException(PublishFailure.signer);
    }
  }

  /// Awaits [step], leaving [lookup] alone if it fails: its relays may be
  /// gone by the time it ends.
  static Future<void> _ignoringOnFailure(
    Future<List<RelayUrl>> lookup,
    Future<void> step,
  ) async {
    try {
      await step;
    } on Object {
      lookup.ignore();
      rethrow;
    }
  }

  /// Publishes [signed] on [home], which must take it, and on [others], as
  /// far as they do.
  Future<void> _publish(
    NostrSigner signer,
    Nip01Event signed, {
    required SignerWait? wait,
    RelayUrl? home,
    List<RelayUrl> others = const [],
  }) async {
    final atHome = home == null
        ? null
        : _publishes.publish(
            signed,
            relays: [home],
            auth: AuthPolicy.require(signer),
            timeout: timeout,
          );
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
    final outcomes = atHome == null
        ? null
        : await patiently(
            atHome.done,
            wait: wait,
            limit: timeout * 3,
            otherwise: () => atHome.outcomes,
          );
    // The signer answers their authentication until they are done.
    await patiently(there, wait: wait, limit: timeout * 3, otherwise: () {});
    if (wait?.isCancelled ?? false) return;
    if (home != null && outcomes?[home]?.accepted != true) {
      throw const PublishException(PublishFailure.relay);
    }
  }

  /// Whether [url] is a path of the server's relay at [home].
  static bool _onServer(RelayUrl url, RelayUrl home) {
    final relay = Uri.parse(url);
    final server = Uri.parse(home);
    return relay.host == server.host && relay.port == server.port;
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
