import 'package:flutter/foundation.dart';

import '../delivery/seen.dart';
import '../history/history_item.dart';
import '../protocol/payload.dart';

/// What arrived while the window was not in front, for the menu bar.
class Unread extends ValueNotifier<int> {
  Unread() : super(0);

  final _waiting = <Payload>[];

  void received(Payload payload, {required bool inFront}) {
    if (inFront || _countOf(payload) == 0) return;
    // Only what tells whether it was seen on another device.
    _waiting.add(
      Payload(
        version: payload.version,
        keys: payload.keys,
        type: payload.type,
        at: payload.at,
        id: payload.id,
        count: payload.count,
      ),
    );
    value += _countOf(payload);
  }

  /// What the user saw on another device no longer counts.
  void seenElsewhere(Seen seen) {
    _waiting.removeWhere(seen.covers);
    value = _waiting.fold(0, (count, payload) => count + _countOf(payload));
  }

  void seen() {
    _waiting.clear();
    value = 0;
  }
}

int _countOf(Payload payload) => switch (payload.type) {
  PayloadType.summary => payload.count ?? 0,
  _ => isEvent(payload) ? 1 : 0,
};
