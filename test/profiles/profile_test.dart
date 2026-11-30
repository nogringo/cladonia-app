import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('display_name comes first, whitespace is flattened', () {
    final profile = Profile.parse(
      '{"name":"alice","display_name":"  Alice\\n Liddell ","picture":"https://example.com/a.png"}',
    )!;
    expect(profile.name, 'Alice Liddell');
    expect(profile.picture, 'https://example.com/a.png');
  });

  test('name stands in for a missing display_name', () {
    expect(Profile.parse('{"name":"alice","display_name":""}')!.name, 'alice');
  });

  test('only https pictures are kept', () {
    expect(
      Profile.parse('{"picture":"http://example.com/a.png"}')!.picture,
      isNull,
    );
    expect(Profile.parse('{"picture":"javascript:alert(1)"}')!.picture, isNull);
  });

  test('content that is not a JSON object is no profile', () {
    expect(Profile.parse('not json'), isNull);
    expect(Profile.parse('[1, 2]'), isNull);
  });

  test('a short npub keeps both ends', () {
    const pubkey =
        'b22b06b051fd5232966a9344a634d956c3dc33a7f5ecdcad9ed11ddc4120a7f2';
    expect(npubOf(pubkey), startsWith('npub1kg4sdvz3'));
    expect(shortNpub(pubkey), 'npub1kg4sdvz...quw5te');
  });

  test('a server names its relay and push service after its host', () {
    final production = ServerAddresses.of(Uri.parse('https://cladonia.net'));
    expect(production.relay.toString(), 'wss://relay.cladonia.net');
    expect(production.push.toString(), 'wss://push.cladonia.net');
    final local = ServerAddresses.of(Uri.parse('http://localhost:5173'));
    expect(local.relay.toString(), 'ws://localhost:7777');
    expect(local.push.toString(), 'ws://localhost:7778');
  });
}
