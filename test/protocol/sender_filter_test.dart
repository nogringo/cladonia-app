import 'dart:convert';
import 'dart:math';

import 'package:cladonia/protocol/models.dart';
import 'package:flutter_test/flutter_test.dart';

String _key(Random random) =>
    List.generate(64, (_) => random.nextInt(16).toRadixString(16)).join();

/// As the server sends it: the first 8 bytes of each key, sorted, end to end.
SenderFilter _filter(List<String> allowed, {List<String> muted = const []}) {
  final prefixes = {for (final key in allowed) key.substring(0, 16)}.toList()
    ..sort();
  return SenderFilter.fromJson({
    'senders': 'trusted',
    'allowed': base64.encode([
      for (final prefix in prefixes)
        for (var i = 0; i < 16; i += 2)
          int.parse(prefix.substring(i, i + 2), radix: 16),
    ]),
    'muted': muted,
  });
}

void main() {
  final random = Random(7);

  test('finds each allowed key among thousands, and no other', () {
    final allowed = List.generate(5000, (_) => _key(random));
    final filter = _filter(allowed);

    for (final key in allowed) {
      expect(filter.lets(key), isTrue, reason: key);
    }
    for (var i = 0; i < 1000; i++) {
      expect(filter.lets(_key(random)), isFalse);
    }
    expect(filter.lets('not a key'), isFalse);
  });

  test('a muted key never passes, the senders setting aside or not', () {
    final muted = _key(random);
    final filter = _filter([muted], muted: [muted]);

    expect(filter.lets(muted), isFalse);
    expect(filter.lets(muted, bySenders: false), isFalse);
    expect(filter.lets(_key(random), bySenders: false), isTrue);
  });

  test('without a list, everyone passes, and it is kept as it came', () {
    final filter = SenderFilter.fromJson({
      'senders': 'everyone',
      'allowed': null,
      'muted': <String>[],
    }, etag: '"v1"');

    expect(filter.lets(_key(random)), isTrue);
    final kept = SenderFilter.fromJson(filter.toJson());
    expect(kept.etag, '"v1"');
    expect(kept.senders, Senders.everyone);
    expect(kept.allowed, isNull);
  });
}
