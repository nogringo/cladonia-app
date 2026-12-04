import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';

import '../device/device_service.dart';
import '../login/key_login.dart';
import '../protocol/payload.dart';
import '../protocol/server.dart';

enum DeletionFailure {
  /// None of the message's keys is logged in on this device.
  noLogin,

  /// The signer refused, or did not answer.
  signer,

  /// The server's relay did not take the deletion.
  relay,
}

class DeletionException implements Exception {
  const DeletionException(this.failure);

  final DeletionFailure failure;

  @override
  String toString() => 'DeletionException(${failure.name})';
}

/// A gift wrap this device decrypted: its recipient deletes it (NIP-59). A
/// kind 4 belongs to its author (NIP-09).
bool canDelete(Payload payload) => payload.wrapped && payload.id != null;

abstract interface class MessageDeleter {
  /// Throws a [DeletionException].
  Future<void> delete(Payload payload);
}

/// Deletes a gift wrap as its recipient: a kind 5 signed by the key in its
/// `p` tag, naming the wrap's id, the only id a relay holds. It goes to the
/// server's relay, which must take it, and to the key's NIP-17 relays (kind
/// 10050), where the sender may have left the same wrap.
class WrapDeletion implements MessageDeleter {
  WrapDeletion({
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

  /// For the signature, and for the relays' answers.
  final Duration timeout;

  /// For the key's NIP-17 relays.
  final Duration lookupWait;

  static const _deletion = 5;
  static const _giftWrap = '1059';

  @override
  Future<void> delete(Payload payload) async {
    final id = payload.id;
    final pairing = await _device.pairing();
    final logins = await _device.logins();
    final login = [for (final key in payload.keys) ?logins[key]?.login]
        .firstOrNull;
    if (id == null || pairing == null || login == null) {
      throw const DeletionException(DeletionFailure.noLogin);
    }
    final home = _relayOf(pairing.origin);
    final inboxes = _inboxRelays(home, login.pubkey);
    final signer = _signerOf(login);
    try {
      final Nip01Event request;
      try {
        request = await signer
            .sign(
              Nip01Event(
                pubkey: login.pubkey,
                kind: _deletion,
                tags: [
                  ['e', id],
                  ['k', _giftWrap],
                ],
                content: '',
              ),
            )
            .timeout(timeout);
      } on Exception {
        throw const DeletionException(DeletionFailure.signer);
      }
      // The server's relay asks every writer to authenticate (NIP-42).
      final atHome = _publishes
          .publish(
            request,
            relays: [home],
            auth: AuthPolicy.require(signer),
            timeout: timeout,
          )
          .done;
      final others = [
        for (final url in await inboxes)
          if (url != home) url,
      ];
      final elsewhere = others.isEmpty
          ? Future<void>.value()
          : _publishes
                .publish(
                  request,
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
      await elsewhere.timeout(timeout * 3, onTimeout: () {});
      if (outcomes[home]?.accepted != true) {
        throw const DeletionException(DeletionFailure.relay);
      }
    } finally {
      unawaited(signer.dispose());
    }
    await _device.markDeleted(id);
  }

  /// The key's kind 10050, from the server's relay, the indexers and the
  /// key's write relays (NIP-65), as far as found in [lookupWait].
  Future<List<RelayUrl>> _inboxRelays(RelayUrl home, String pubkey) async {
    final known = [home, for (final url in _indexers) ?RelayUrl.tryParse(url)];
    final fetcher = DmRelaysFetcher(
      reqs: _reqs,
      relays: known,
      timeout: lookupWait,
      nip65Fetcher: Nip65Fetcher(
        reqs: _reqs,
        relays: known,
        timeout: lookupWait,
      ),
    );
    Nip01Event? newest;
    try {
      await fetcher
          .watch(pubkey)
          .forEach((list) => newest = list)
          .timeout(lookupWait, onTimeout: () {});
    } on Exception {
      // What was found serves.
    }
    return switch (newest) {
      final list? => dmRelaysOf(list),
      null => const [],
    };
  }
}

RelayUrl _serverRelay(Uri origin) =>
    RelayUrl.parse(ServerAddresses.of(origin).relay.toString());
