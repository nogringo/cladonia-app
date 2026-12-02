/// Where a Cladonia server's relay and notification service live, from the
/// origin of its website (docs/protocol.md, section 8).
class ServerAddresses {
  const ServerAddresses({required this.relay, required this.push});

  factory ServerAddresses.of(Uri origin) {
    if (origin.scheme == 'http') {
      // The local stack of the server's repository.
      return ServerAddresses(
        relay: Uri(scheme: 'ws', host: origin.host, port: 7777),
        push: Uri(scheme: 'ws', host: origin.host, port: 7778),
      );
    }
    return ServerAddresses(
      relay: Uri(scheme: 'wss', host: 'relay.${origin.host}'),
      push: Uri(scheme: 'wss', host: 'push.${origin.host}'),
    );
  }

  final Uri relay;
  final Uri push;
}

/// Where profiles and the NIP-65 lists that lead to them are looked up besides
/// the server's relay, as the server does (docs/protocol.md, section 8).
const profileRelays = ['wss://purplepag.es', 'wss://user.kindpag.es'];

/// Where a login goes while this device has no server: Cladonia, or the
/// server given with `--dart-define=CLADONIA_ORIGIN=<origin>` in development.
final defaultOrigin = Uri.parse(
  const String.fromEnvironment(
    'CLADONIA_ORIGIN',
    defaultValue: 'https://cladonia.net',
  ),
);
