import 'dart:io';

import 'package:cladonia/opening/clients.dart';
import 'package:cladonia/opening/event_opener.dart';
import 'package:cladonia/opening/event_ref.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final clients = parseClients(File('assets/clients.json').readAsStringSync());
  final platforms = {
    'web',
    for (final platform in DevicePlatform.values) platform.name,
  };
  final sample = EventRef.parse(
    Nevent(eventId: 'ab' * 32, relays: ['wss://relay.cladonia.net']).encode(),
  )!;

  bool isLink(String text) =>
      Uri.tryParse(text)?.hasScheme == true &&
      !text.contains(RegExp(r'[\s{}]'));

  test('the web viewer is in the list', () {
    expect(clients.map((client) => client.id), contains(EventOpener.viewerId));
  });

  test('the web viewer opens articles, which other clients may not', () {
    final viewer = clients.firstWhere(
      (client) => client.id == EventOpener.viewerId,
    );
    expect(viewer.links['web']?.article, isNotNull);
  });

  test('ids are unique', () {
    final ids = clients.map((client) => client.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
  });

  for (final client in clients) {
    test('${client.id} has valid links', () {
      expect(client.name.trim(), isNotEmpty);
      expect(client.links, isNotEmpty);
      for (final MapEntry(key: platform, value: links)
          in client.links.entries) {
        expect(platforms, contains(platform), reason: client.id);
        expect(
          eventPlaceholders.any(links.event.contains),
          isTrue,
          reason: '${client.id} $platform: no placeholder',
        );
        final event = sample.fill(links.event);
        expect(isLink(event), isTrue, reason: event);
        final article = switch (links.article) {
          final format? => format.replaceAll(addressPlaceholder, 'naddr1'),
          null => null,
        };
        final live = links.live?.replaceAll(addressPlaceholder, 'naddr1');
        expect(
          links.article?.contains(addressPlaceholder) ?? true,
          isTrue,
          reason: '${client.id} $platform: no article placeholder',
        );
        expect(
          links.live?.contains(addressPlaceholder) ?? true,
          isTrue,
          reason: '${client.id} $platform: no live placeholder',
        );
        for (final other in [?article, ?live, ?links.messages, ?links.home]) {
          expect(isLink(other), isTrue, reason: other);
        }
        if (platform == 'web') {
          for (final link in [
            event,
            ?article,
            ?live,
            ?links.messages,
            ?links.home,
          ]) {
            expect(Uri.parse(link).scheme, 'https', reason: link);
          }
        }
      }
    });
  }
}
