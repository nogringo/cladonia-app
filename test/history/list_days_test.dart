import 'package:cladonia/history/history_item.dart';
import 'package:cladonia/history/list_days.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';

final _alice = 'aa' * 32;
final _note = '0f' * 32;
var _ids = 0;

HistoryItem _item(
  PayloadType type,
  DateTime at, {
  String? thread,
  List<String>? keys,
}) => HistoryItem(
  payload: Payload(
    version: 1,
    keys: keys ?? [_alice],
    type: type,
    at: at.toUtc(),
    id: (++_ids).toRadixString(16).padLeft(64, '0'),
    thread: thread,
  ),
);

void main() {
  final today = DateTime(2026, 12, 2, 15);
  final yesterday = DateTime(2026, 12, 1, 23, 50);

  test('one day gathers what one note received, at its newest place', () {
    final days = daysOf([
      _item(PayloadType.reaction, today, thread: _note),
      _item(PayloadType.reply, today, thread: _note),
      _item(PayloadType.reaction, today, thread: _note),
      _item(PayloadType.zap, today, thread: _note),
      _item(PayloadType.reaction, today, thread: '1f' * 32),
    ]);

    expect(days, hasLength(1));
    expect(days.single.date, DateTime(2026, 12, 2));
    expect(
      [for (final row in days.single.rows) row.items.length],
      [2, 1, 1, 1],
      reason: 'a reply stays alone, and a zap is not a reaction',
    );
    expect(days.single.rows.first.newest.payload.type, PayloadType.reaction);
  });

  test('each day has its own rows', () {
    final days = daysOf([
      _item(PayloadType.reaction, today, thread: _note),
      _item(PayloadType.reaction, yesterday, thread: _note),
      _item(PayloadType.reaction, yesterday, thread: _note),
    ]);

    expect(
      [for (final day in days) day.date],
      [DateTime(2026, 12, 2), DateTime(2026, 12, 1)],
    );
    expect(days.last.rows.single.items, hasLength(2));
    expect(days.first.rows.single.key, isNot(days.last.rows.single.key));
  });

  test('the same note for another account is another row', () {
    final days = daysOf([
      _item(PayloadType.repost, today, thread: _note),
      _item(PayloadType.repost, today, thread: _note, keys: ['bb' * 32]),
    ]);

    expect(days.single.rows, hasLength(2));
  });
}
