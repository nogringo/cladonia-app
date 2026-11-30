import 'package:flutter/foundation.dart';

import '../history/history_item.dart';
import '../protocol/payload.dart';

/// What arrived while the window was not in front, for the menu bar.
class Unread extends ValueNotifier<int> {
  Unread() : super(0);

  void received(Payload payload, {required bool inFront}) {
    if (inFront) return;
    if (isEvent(payload)) {
      value++;
    } else if (payload.type == PayloadType.summary) {
      value += payload.count ?? 0;
    }
  }

  void seen() => value = 0;
}
