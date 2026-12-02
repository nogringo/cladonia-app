import '../protocol/payload.dart';
import 'history_item.dart';

/// One row of the list: a notification, or the reactions, reposts or zaps of
/// one day about one note, newest first.
class ListRow {
  ListRow(this.key, this.items);

  /// Unique in the list, and the same while new items join the row.
  final String key;
  final List<HistoryItem> items;

  HistoryItem get newest => items.first;
}

/// The rows of one day, newest first.
class ListDay {
  ListDay(this.date, this.rows);

  /// Local midnight.
  final DateTime date;
  final List<ListRow> rows;
}

/// Splits [items], newest first, by local day, and gathers what one day
/// brought about each note, so that a popular note does not bury the
/// replies.
List<ListDay> daysOf(List<HistoryItem> items) {
  final days = <ListDay>[];
  for (final item in items) {
    final at = item.payload.at.toLocal();
    final date = DateTime(at.year, at.month, at.day);
    if (days.lastOrNull?.date != date) days.add(ListDay(date, []));
    final rows = days.last.rows;
    final key = switch (_noteOf(item.payload)) {
      final note? => '${date.millisecondsSinceEpoch} $note',
      null => item.eventId,
    };
    final row = rows.where((row) => row.key == key).firstOrNull;
    if (row == null) {
      rows.add(ListRow(key, [item]));
    } else {
      row.items.add(item);
    }
  }
  return days;
}

/// The server names the note reacted to, reposted or zapped as the thread.
String? _noteOf(Payload payload) => switch (payload) {
  Payload(
    type: PayloadType.reaction || PayloadType.repost || PayloadType.zap,
    :final thread?,
  ) =>
    '${payload.type.name} $thread ${([...payload.keys]..sort()).join(',')}',
  _ => null,
};
