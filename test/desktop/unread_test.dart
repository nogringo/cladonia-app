import 'package:cladonia/desktop/unread.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';

Payload _payload(PayloadType type, {String? id, int? count}) => Payload(
  version: 1,
  keys: ['aa' * 32],
  type: type,
  at: DateTime.utc(2026, 11, 30),
  id: id,
  count: count,
);

void main() {
  test('what arrives while the window is not in front counts', () {
    final unread = Unread();

    unread.received(_payload(PayloadType.reply, id: '01' * 32), inFront: false);
    unread.received(_payload(PayloadType.dm, id: '02' * 32), inFront: false);
    unread.received(_payload(PayloadType.summary, count: 12), inFront: false);
    unread.received(_payload(PayloadType.test), inFront: false);

    expect(unread.value, 14);
    unread.seen();
    expect(unread.value, 0);
  });

  test('what arrives in front of the user does not', () {
    final unread = Unread();

    unread.received(_payload(PayloadType.reply, id: '01' * 32), inFront: true);

    expect(unread.value, 0);
  });
}
