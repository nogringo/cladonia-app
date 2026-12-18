import '../device/device_service.dart';
import '../protocol/payload.dart';
import 'conversations.dart';

/// Tells the server what the user saw on this device, so that their other
/// devices take it off their screen (docs/protocol.md, section 12). When
/// the server cannot be reached, it stays there until it is seen there.
class SeenReport {
  const SeenReport(this._device);

  final DeviceService _device;

  /// What the server takes at once.
  static const maxIds = 16;

  /// The notification of [payload] was tapped, or one of its actions
  /// chosen: the events it stood for.
  Future<void> notification(Payload payload) async {
    try {
      final stored = (await _device.conversations())[conversationOf(payload)];
      final ids = {?payload.id, ..._eventsOf(stored)};
      if (ids.isEmpty) return;
      await _device.reportSeen(ids: ids.take(maxIds).toList());
    } on Exception {
      return;
    }
  }

  /// The app's window lists everything this device received, and what its
  /// list holds up to [listed].
  Future<void> everything({DateTime? listed}) async {
    try {
      final received = await _device.historyUpTo();
      final upTo = switch ((listed, received)) {
        (final a?, final b?) => a.isAfter(b) ? a : b,
        (final a, final b) => a ?? b,
      };
      if (upTo != null) await _device.reportSeen(upTo: upTo);
    } on Exception {
      return;
    }
  }

  Iterable<String> _eventsOf(Object? stored) {
    try {
      return Conversation.fromJson(stored! as Map<String, Object?>).events
          .map((event) => event.id)
          .nonNulls;
    } on Object {
      // None on the screen, or written by another version.
      return const [];
    }
  }
}
