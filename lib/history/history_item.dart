import '../protocol/models.dart';
import '../protocol/payload.dart';

/// One event in the list: the server keeps a row per key, the push names
/// every key at once, and both become one item.
class HistoryItem {
  const HistoryItem({required this.payload, this.serverId});

  factory HistoryItem.fromJson(Map<String, Object?> json) => switch (json) {
    {'payload': Map<String, Object?> payload} => HistoryItem(
      payload: Payload.fromJson(payload),
      serverId: json['server_id'] as int?,
    ),
    _ => throw const FormatException('invalid history item'),
  };

  final Payload payload;

  /// The smallest id of its rows in the server's history, null for what
  /// arrived by push and was not read from the history yet.
  final int? serverId;

  String get eventId => payload.id!;

  HistoryItem merge(HistoryItem other) => HistoryItem(
    payload: mergePayloads(payload, other.payload),
    serverId: switch ((serverId, other.serverId)) {
      (final a?, final b?) => a < b ? a : b,
      (final a, final b) => a ?? b,
    },
  );

  Map<String, Object?> toJson() => {
    'payload': payload.toJson(),
    'server_id': ?serverId,
  };
}

/// An event that notifies several keys shows once, with the highest-ranked
/// type among them, as the server does for a push.
Payload mergePayloads(Payload a, Payload b) => a.copyWith(
  keys: List.unmodifiable({...a.keys, ...b.keys}),
  type: _rank(b.type) < _rank(a.type) ? b.type : a.type,
);

int _rank(PayloadType type) => switch (type) {
  PayloadType.dm => 0,
  PayloadType.reply => 1,
  PayloadType.zap => 2,
  PayloadType.mention => 3,
  PayloadType.repost => 4,
  PayloadType.reaction => 5,
  _ => 6,
};

/// Whether a payload stands for an event, which the history keeps.
bool isEvent(Payload payload) =>
    payload.id != null &&
    payload.type != PayloadType.summary &&
    payload.type != PayloadType.test;

/// Rows of the server's history, newest first, merged per event.
List<HistoryItem> itemsOf(List<HistoryEntry> entries) {
  final items = <String, HistoryItem>{};
  for (final entry in entries) {
    if (!isEvent(entry.payload)) continue;
    final item = HistoryItem(payload: entry.payload, serverId: entry.id);
    items.update(
      entry.payload.id!,
      (existing) => existing.merge(item),
      ifAbsent: () => item,
    );
  }
  return items.values.toList();
}
