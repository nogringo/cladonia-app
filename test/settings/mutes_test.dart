import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:cladonia/settings/mutes.dart';
import 'package:flutter_test/flutter_test.dart';

Payload _payload(PayloadType type, {String? author, String? thread}) => Payload(
  version: 1,
  keys: ['aa' * 32],
  type: type,
  at: DateTime.utc(2026, 11, 30),
  id: '01' * 32,
  author: author,
  thread: thread,
);

void main() {
  final author = 'bb' * 32;
  final thread = '02' * 32;

  test('an event offers to mute its sender and its thread', () {
    final reply = _payload(PayloadType.reply, author: author, thread: thread);

    expect(mutesOffered(reply), [MuteKind.account, MuteKind.thread]);
    expect(muteTarget(reply, MuteKind.account), author);
    expect(muteTarget(reply, MuteKind.thread), thread);
  });

  test('only what the payload names is offered', () {
    expect(mutesOffered(_payload(PayloadType.zap, author: author)), [
      MuteKind.account,
    ]);
    expect(mutesOffered(_payload(PayloadType.repost, thread: thread)), [
      MuteKind.thread,
    ]);
  });

  test('a summary, a test and an unknown type offer nothing', () {
    for (final type in [
      PayloadType.summary,
      PayloadType.test,
      PayloadType.unknown,
    ]) {
      expect(
        mutesOffered(_payload(type, author: author, thread: thread)),
        isEmpty,
        reason: type.name,
      );
    }
  });

  test('an article offers its author, a live its host, and no thread', () {
    for (final type in [PayloadType.article, PayloadType.live]) {
      final published = _payload(type, author: author, thread: thread);

      expect(mutesOffered(published), [MuteKind.account]);
      expect(mutesOffered(_payload(type)), isEmpty);
    }
  });

  test('a private message offers its sender once the device read it', () {
    expect(mutesOffered(_payload(PayloadType.dm)), isEmpty);
    for (final type in [
      PayloadType.dm,
      PayloadType.dmReaction,
      PayloadType.mail,
    ]) {
      expect(mutesOffered(_payload(type, author: author, thread: thread)), [
        MuteKind.account,
      ], reason: type.name);
    }
  });

  test('an email from outside Nostr does not offer its bridge', () {
    final bridged = _payload(
      PayloadType.mail,
      author: author,
    ).copyWith(address: 'bob@example.com');

    expect(mutesOffered(bridged), isEmpty);
  });
}
