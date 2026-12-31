import 'dart:convert';
import 'dart:io';

import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _serverJson(String name) {
  final fixture = jsonDecode(
    File('test/fixtures/server_payloads.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final payload = fixture['payloads'][name] as Map<String, dynamic>;
  return jsonDecode(payload['json'] as String) as Map<String, dynamic>;
}

void main() {
  test('a reply from the server', () {
    final payload = Payload.fromJson(_serverJson('reply'));
    expect(payload.version, 1);
    expect(payload.type, PayloadType.reply);
    expect(payload.keys, ['ab' * 32, 'cd' * 32]);
    expect(payload.at, DateTime.utc(2025, 11, 30, 10, 53, 20));
    expect(payload.id, '01' * 32);
    expect(payload.thread, '02' * 32);
    expect(payload.author, '03' * 32);
    expect(payload.name, 'Alice');
    expect(payload.picture, 'https://example.com/alice.png');
    expect(payload.content, 'Héllo 👋 from the other side');
    expect(payload.link, 'nostr:nevent1example');
    expect(payload.amountMsat, isNull);
  });

  test('a direct message names no sender', () {
    final payload = Payload.fromJson(_serverJson('dm'));
    expect(payload.type, PayloadType.dm);
    expect(payload.id, '04' * 32);
    expect(payload.author, isNull);
    expect(payload.name, isNull);
    expect(payload.content, isNull);
  });

  test('zaps and summaries carry their numbers', () {
    final zap = Payload.fromJson({
      'v': 1,
      'keys': ['ab' * 32],
      'type': 'zap',
      'at': 0,
      'amount_msat': 21000,
    });
    expect(zap.amountMsat, 21000);
    final summary = Payload.fromJson({
      'v': 1,
      'keys': ['ab' * 32],
      'type': 'summary',
      'at': 0,
      'count': 12,
    });
    expect(summary.count, 12);
  });

  test('an article carries its title, its summary and its address', () {
    final json = {
      'v': 3,
      'keys': ['ab' * 32],
      'type': 'article',
      'at': 1764500000,
      'id': 'cd' * 32,
      'author': 'ef' * 32,
      'name': 'Alice',
      'title': 'Why lichens grow slowly',
      'content': 'A summary',
      'link': 'nostr:naddr1example',
    };
    final article = Payload.fromJson(json);
    expect(article.type, PayloadType.article);
    expect(article.title, 'Why lichens grow slowly');
    expect(article.content, 'A summary');
    expect(article.toJson(), json);
  });

  test('a live carries its host, its title and its address', () {
    final json = {
      'v': 4,
      'keys': ['ab' * 32],
      'type': 'live',
      'at': 1764500000,
      'id': 'cd' * 32,
      'author': 'ef' * 32,
      'name': 'Alice',
      'title': 'Lichen walk',
      'link': 'nostr:naddr1example',
    };
    final live = Payload.fromJson(json);
    expect(live.type, PayloadType.live);
    expect(live.title, 'Lichen walk');
    expect(live.toJson(), json);
  });

  test('an email keeps what the device read of it', () {
    final email = Payload(
      version: 1,
      keys: ['ab' * 32],
      type: PayloadType.mail,
      at: DateTime.utc(2026, 12),
      id: 'cd' * 32,
      subject: 'Lunch',
      address: 'bob@example.com',
    );
    final again = Payload.fromJson(email.toJson());
    expect(again.type, PayloadType.mail);
    expect(again.subject, 'Lunch');
    expect(again.address, 'bob@example.com');
  });

  test('custom emojis come by shortcode, and nothing else passes for them', () {
    final json = {
      'v': 1,
      'keys': ['ab' * 32],
      'type': 'reaction',
      'at': 0,
      'content': ':purple:',
      'emojis': {'purple': 'https://example.com/purple.png'},
    };
    final payload = Payload.fromJson(json);
    expect(payload.emojis, {'purple': 'https://example.com/purple.png'});
    expect(Payload.fromJson(payload.toJson()).emojis, payload.emojis);
    expect(
      () => Payload.fromJson({
        ...json,
        'emojis': {'purple': 1},
      }),
      throwsFormatException,
    );
  });

  test('a later version keeps what the app understands', () {
    final payload = Payload.fromJson({
      'v': 2,
      'keys': ['ab' * 32],
      'type': 'quote',
      'at': 0,
      'content': 'hi',
      'new_field': true,
    });
    expect(payload.type, PayloadType.unknown);
    expect(payload.content, 'hi');
  });

  test('what was seen on another device names events, a time, or both', () {
    final payload = Payload.fromJson({
      'v': 2,
      'keys': ['ab' * 32],
      'type': 'seen',
      'at': 1764500200,
      'ids': ['01' * 32],
      'up_to': 1764500100,
    });
    expect(payload.type, PayloadType.seen);
    expect(payload.ids, ['01' * 32]);
    expect(
      payload.upTo,
      DateTime.fromMillisecondsSinceEpoch(1764500100 * 1000, isUtc: true),
    );
    expect(Payload.fromJson(payload.toJson()).toJson(), payload.toJson());
    expect(
      () => Payload.fromJson({...payload.toJson(), 'ids': 'all'}),
      throwsFormatException,
    );
  });

  test('a payload without its required fields is refused', () {
    expect(
      () => Payload.fromJson({'v': 1, 'type': 'reply', 'at': 0}),
      throwsFormatException,
    );
    expect(
      () => Payload.fromJson({
        'v': 1,
        'keys': [1],
        'type': 'reply',
        'at': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => Payload.fromJson({
        'v': 1,
        'keys': <String>[],
        'type': 'reply',
        'at': 0,
        'content': 3,
      }),
      throwsFormatException,
    );
  });
}
