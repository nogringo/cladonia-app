import 'dart:convert';

import '../protocol/models.dart';

/// What a link format may hold in place of the event.
const eventPlaceholders = ['{nevent}', '{note}', '{hex}'];

/// The links of a client on one platform: an event, an article, a live, its
/// private messages, and the client itself.
class ClientLinks {
  const ClientLinks({
    required this.event,
    this.article,
    this.live,
    this.messages,
    this.home,
  });

  factory ClientLinks.fromJson(Map<String, Object?> json) => switch (json) {
    {'event': String event} => ClientLinks(
      event: event,
      article: json['article'] as String?,
      live: json['live'] as String?,
      messages: json['messages'] as String?,
      home: json['home'] as String?,
    ),
    _ => throw const FormatException('a client link needs an event format'),
  };

  /// Holds one of [eventPlaceholders].
  final String event;

  /// Holds `{naddr}`. Null for a client that shows no article (NIP-23).
  final String? article;

  /// Holds `{naddr}`. Null for a client that plays no live (NIP-53).
  final String? live;
  final String? messages;
  final String? home;
}

/// A Nostr client of `assets/clients.json`.
class KnownClient {
  const KnownClient({
    required this.id,
    required this.name,
    required this.links,
  });

  factory KnownClient.fromJson(Map<String, Object?> json) => switch (json) {
    {
      'id': String id,
      'name': String name,
      'links': Map<String, Object?> links,
    } =>
      KnownClient(
        id: id,
        name: name,
        links: {
          for (final MapEntry(:key, :value) in links.entries)
            key: ClientLinks.fromJson(value! as Map<String, Object?>),
        },
      ),
    _ => throw const FormatException('a client needs an id, a name and links'),
  };

  final String id;
  final String name;

  /// By platform: `web` everywhere, or the name of a [DevicePlatform] for the
  /// client's own app there.
  final Map<String, ClientLinks> links;

  /// The app on [platform], tried first, then the website.
  List<ClientLinks> on(DevicePlatform platform) => [
    ?links[platform.name],
    ?links['web'],
  ];

  bool hasAppOn(DevicePlatform platform) => links.containsKey(platform.name);

  /// The website's host, such as `primal.net`.
  String? get webHost {
    final web = links['web'];
    return web == null ? null : Uri.tryParse(web.event)?.host;
  }
}

List<KnownClient> parseClients(String json) => [
  for (final client in jsonDecode(json) as List<Object?>)
    KnownClient.fromJson(client! as Map<String, Object?>),
];
