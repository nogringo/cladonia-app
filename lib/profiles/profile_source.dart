import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';

import 'profile.dart';

abstract interface class ProfileSource {
  /// The profiles found, by key. A key without one is left out.
  Future<Map<String, Profile>> fetch(List<String> pubkeys);
}

/// Reads kind 0 events on relays, newest first, with their signatures checked.
class RelayProfileSource implements ProfileSource {
  RelayProfileSource(RelayManager relays, List<String> urls)
    : _reqs = RelayReqs(
        relayManager: relays,
        eventVerifier: const Bip340EventVerifier(),
      ),
      _urls = [for (final url in urls) ?RelayUrl.tryParse(url)];

  final RelayReqs _reqs;
  final List<RelayUrl> _urls;

  static const timeout = Duration(seconds: 4);

  @override
  Future<Map<String, Profile>> fetch(List<String> pubkeys) async {
    if (pubkeys.isEmpty || _urls.isEmpty) return {};
    final filter = Filter(kinds: [0], authors: pubkeys, limit: pubkeys.length);
    final req = _reqs.req(
      relays: {
        for (final url in _urls) url: [filter],
      },
      timeout: timeout,
    );
    final newest = <String, Nip01Event>{};
    await for (final received in req.events) {
      final event = received.event;
      final known = newest[event.pubkey];
      if (known == null || event.createdAt > known.createdAt) {
        newest[event.pubkey] = event;
      }
    }
    return {
      for (final MapEntry(key: pubkey, value: event) in newest.entries)
        pubkey: ?Profile.parse(event.content),
    };
  }
}
