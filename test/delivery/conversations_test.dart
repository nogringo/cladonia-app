import 'dart:typed_data';

import 'package:cladonia/delivery/conversations.dart';
import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/notifier.dart';
import 'package:cladonia/delivery/pictures.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/l10n/generated/app_localizations_en.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;
final _carol = 'cc' * 32;
final _dave = 'dd' * 32;
final _root = '01' * 32;
var _next = 0;

Payload _event(
  PayloadType type, {
  String? account,
  String? author,
  String? name,
  String? thread,
  String? content,
  String? picture,
  String? id,
}) => Payload(
  version: 1,
  keys: [account ?? _alice],
  type: type,
  at: DateTime.utc(2026, 11, 30, 12, _next++),
  id: id ?? (_next.toRadixString(16).padLeft(2, '0') * 32),
  thread: thread,
  author: author,
  name: name,
  content: content,
  picture: picture,
);

class FakePictures implements PictureSource {
  final asked = <String>[];

  @override
  Future<Uint8List?> avatar(String url) async {
    asked.add(url);
    return Uint8List.fromList([1, 2, 3]);
  }
}

void main() {
  group('conversationOf', () {
    test('gathers the events of one thread, for one account', () {
      final reply = _event(PayloadType.reply, author: _bob, thread: _root);
      final zap = _event(PayloadType.zap, author: _carol, thread: _root);
      final other = _event(
        PayloadType.reply,
        account: _dave,
        author: _bob,
        thread: _root,
      );
      expect(conversationOf(reply), conversationOf(zap));
      expect(conversationOf(reply), isNot(conversationOf(other)));
      expect(
        conversationOf(reply),
        isNot(conversationOf(_event(PayloadType.reply, thread: '02' * 32))),
      );
    });

    test('gathers the private messages of an account, or of a sender', () {
      expect(
        conversationOf(_event(PayloadType.dm)),
        conversationOf(_event(PayloadType.dm)),
      );
      expect(
        conversationOf(_event(PayloadType.dm, author: _bob)),
        isNot(conversationOf(_event(PayloadType.dm, author: _carol))),
      );
      expect(
        conversationOf(_event(PayloadType.dm, author: _bob)),
        isNot(conversationOf(_event(PayloadType.dm))),
      );
    });

    test('gathers the messages of a group, whoever sends them', () {
      Payload said(String author, List<String> participants) => _event(
        PayloadType.dm,
        author: author,
      ).copyWith(participants: participants);
      final group = [_alice, _bob, _carol];
      expect(
        conversationOf(said(_bob, group)),
        conversationOf(said(_carol, group)),
      );
      expect(
        conversationOf(said(_bob, group)),
        isNot(conversationOf(said(_bob, [_alice, _bob]))),
      );
    });

    test('gathers the reactions of a conversation, apart from it', () {
      Payload said(PayloadType type, String author) => _event(
        type,
        author: author,
      ).copyWith(participants: [_alice, _bob, _carol]);
      expect(
        conversationOf(said(PayloadType.dmReaction, _bob)),
        conversationOf(said(PayloadType.dmReaction, _carol)),
      );
      expect(
        conversationOf(said(PayloadType.dmReaction, _bob)),
        isNot(conversationOf(said(PayloadType.dm, _bob))),
      );
    });

    test('gathers the emails of a sender, apart from their messages', () {
      Payload email({String? address}) =>
          _event(PayloadType.mail, author: _bob).copyWith(address: address);
      expect(conversationOf(email()), conversationOf(email()));
      expect(
        conversationOf(email()),
        isNot(conversationOf(_event(PayloadType.dm, author: _bob))),
      );
      // A bridge signs the mail of every sender outside Nostr.
      expect(
        conversationOf(email(address: 'a@example.com')),
        isNot(conversationOf(email(address: 'b@example.com'))),
      );
    });

    test('keeps each summary and test apart', () {
      expect(
        conversationOf(_event(PayloadType.summary)),
        isNot(conversationOf(_event(PayloadType.summary))),
      );
    });
  });

  test('a conversation keeps the newest events and counts them all', () {
    var conversation = Conversation.empty;
    final events = [
      for (var i = 0; i < 7; i++) _event(PayloadType.reply, thread: _root),
    ];
    for (final event in events) {
      conversation = conversation.add(event);
    }
    expect(conversation.count, 7);
    expect(conversation.events, hasLength(Conversation.kept));
    expect(conversation.newest, events.last);

    final again = conversation.add(events.last);
    expect(again.count, 7);
    expect(again.events, hasLength(Conversation.kept));
  });

  group('the notifications of a thread', () {
    late AppHarness app;

    setUp(() => app = AppHarness());

    test('gather in one, with a line per event', () async {
      await app.delivery.show(
        _event(
          PayloadType.reply,
          author: _bob,
          name: 'Bob',
          thread: _root,
          content: 'First\nline',
        ),
      );
      await app.delivery.show(
        _event(PayloadType.zap, author: _carol, name: 'Carol', thread: _root),
      );

      final [first, second] = app.notifier.shown;
      expect(second.id, first.id);
      expect(first.text.title, 'Bob replied');
      expect(first.text.lines, isEmpty);
      expect(second.text.title, '2 notifications in a thread');
      expect(second.text.lines, [
        'Carol zapped you',
        'Bob replied: First line',
      ]);
      expect(second.text.body, 'Carol zapped you');
      expect(second.actions, [NotificationAction.muteThread]);
      expect(second.group, _alice);
    });

    test('start again once the notification is gone', () async {
      await app.delivery.show(_event(PayloadType.reply, thread: _root));
      app.notifier.screen.clear();
      await app.delivery.show(
        _event(PayloadType.reply, author: _bob, name: 'Bob', thread: _root),
      );

      expect(app.notifier.shown.last.text.title, 'Bob replied');
      expect((await app.store.conversations()).keys, hasLength(1));
    });

    test('offer to mute their sender when they share one', () async {
      await app.delivery.show(
        _event(PayloadType.reply, author: _bob, thread: _root),
      );
      await app.delivery.show(
        _event(PayloadType.reaction, author: _bob, thread: _root),
      );

      expect(app.notifier.shown.last.actions, [
        NotificationAction.muteAccount,
        NotificationAction.muteThread,
      ]);
    });

    test('list five events, then a count of the others', () async {
      for (var i = 0; i < 7; i++) {
        await app.delivery.show(_event(PayloadType.reply, thread: _root));
      }

      final text = app.notifier.shown.last.text;
      expect(text.title, '7 notifications in a thread');
      expect(text.lines, hasLength(6));
      expect(text.lines.last, 'And 2 more');
    });

    test('stay apart from other threads and accounts', () async {
      await app.delivery.show(_event(PayloadType.reply, thread: _root));
      await app.delivery.show(_event(PayloadType.reply, thread: '02' * 32));
      await app.delivery.show(
        _event(PayloadType.reply, account: _dave, thread: _root),
      );

      expect(app.notifier.shown.map((shown) => shown.id).toSet(), hasLength(3));
      expect(app.notifier.shown.last.group, _dave);
    });
  });

  test('private messages gather in a count, with no lines', () async {
    final app = AppHarness();
    await app.delivery.show(_event(PayloadType.dm));
    await app.delivery.show(_event(PayloadType.dm));
    await app.delivery.show(_event(PayloadType.dm, author: _bob, name: 'Bob'));
    await app.delivery.show(_event(PayloadType.dm, author: _bob, name: 'Bob'));

    final titles = app.notifier.shown.map((shown) => shown.text.title);
    expect(titles, [
      'New private message',
      '2 new private messages',
      'Private message from Bob',
      '2 private messages from Bob',
    ]);
    expect(app.notifier.shown.last.text.lines, isEmpty);
  });

  group('pictures', () {
    late AppHarness app;
    late FakePictures pictures;
    late DeliveryController delivery;

    setUp(() {
      app = AppHarness();
      pictures = FakePictures();
      delivery = DeliveryController(
        accounts: app.accounts,
        device: app.device,
        notifier: app.notifier,
        l10n: AppLocalizationsEn.new,
        pictures: pictures,
      );
    });

    test("show the sender's picture", () async {
      await delivery.show(
        _event(PayloadType.reply, picture: 'https://example.com/bob.png'),
      );

      expect(pictures.asked, ['https://example.com/bob.png']);
      expect(app.notifier.shown.single.picture, [1, 2, 3]);
    });

    test('load nothing once turned off', () async {
      await app.store.saveShowPictures(false);
      await delivery.show(
        _event(PayloadType.reply, picture: 'https://example.com/bob.png'),
      );

      expect(pictures.asked, isEmpty);
      expect(app.notifier.shown.single.picture, isNull);
    });
  });

  test('a removed pairing forgets the conversations', () async {
    final app = AppHarness();
    await app.delivery.show(_event(PayloadType.reply, thread: _root));
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 1,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    await app.store.clearPairing();
    expect(await app.store.conversations(), isEmpty);
  });
}
