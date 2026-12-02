import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';

import 'profile.dart';

abstract interface class ProfileSource {
  /// The profiles found, by key. A key without one is left out.
  Future<Map<String, Profile>> fetch(List<String> pubkeys);
}

/// Reads kind 0 events where their keys publish (NIP-65, docs/protocol.md,
/// section 8): on [urls], and on the write relays of the kinds 10002 found
/// there. Signatures are checked.
class OutboxProfileSource implements ProfileSource {
  OutboxProfileSource(
    RelayManager relays,
    List<String> urls, {
    this.answerWithin = const Duration(milliseconds: 2500),
    Duration timeout = const Duration(seconds: 4),
  }) {
    final reqs = RelayReqs(
      relayManager: relays,
      eventVerifier: const Bip340EventVerifier(),
    );
    final known = [for (final url in urls) ?RelayUrl.tryParse(url)];
    _metadata = MetadataFetcher(
      reqs: reqs,
      relays: known,
      timeout: timeout,
      nip65Fetcher: Nip65Fetcher(reqs: reqs, relays: known, timeout: timeout),
    );
  }

  late final MetadataFetcher _metadata;

  /// What arrived by then is returned. The lookups go on, and a later call
  /// within 10 minutes reuses them.
  final Duration answerWithin;

  @override
  Future<Map<String, Profile>> fetch(List<String> pubkeys) async {
    final newest = <String, Nip01Event>{};
    final watching = [
      for (final pubkey in pubkeys.toSet())
        _metadata
            .watch(pubkey)
            .forEach((event) => newest[pubkey] = event)
            .catchError((Object _) {}),
    ];
    await Future.wait(watching)
        .timeout(answerWithin, onTimeout: () => const []);
    return {
      for (final MapEntry(key: pubkey, value: event) in newest.entries)
        pubkey: ?Profile.parse(event.content),
    };
  }
}
