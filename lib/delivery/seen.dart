import '../protocol/payload.dart';

/// What the user saw on another of their devices (docs/protocol.md,
/// section 12): events by id, and everything that arrived up to a time.
class Seen {
  const Seen({required this.keys, this.ids = const {}, this.upTo});

  factory Seen.of(Payload payload) => Seen(
    keys: payload.keys.toSet(),
    ids: {...?payload.ids},
    upTo: payload.upTo,
  );

  final Set<String> keys;
  final Set<String> ids;
  final DateTime? upTo;

  /// Whether [payload] is part of it. A test was asked for on this device.
  bool covers(Payload payload) =>
      payload.type != PayloadType.test &&
      payload.keys.any(keys.contains) &&
      (ids.contains(payload.id) ||
          (upTo != null && !payload.at.isAfter(upTo!)));
}
