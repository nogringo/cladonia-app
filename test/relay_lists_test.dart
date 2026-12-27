import 'package:cladonia/delivery/relay_lists.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/messages/moderation.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';
import 'support/slow_signer.dart';

final _secret = '01' * 32;
final _pubkey = Bip340Signer(_secret).publicKey;
const _waiting = 'Waiting for your signer. Approve the request there.';
const _card = 'Cladonia is missing from the relay lists of Dana';

void main() {
  late AppHarness app;
  late Map<String, Object?> page;
  final relays = KeyRelays(RelayUrl.parse('wss://relay.cladonia.net'), _pubkey);

  setUp(() async {
    app = AppHarness();
    page = {
      'account': {'id': 9},
      'invitations': [],
    };
    app.server.on('GET /api/account', (_) => json(page));
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_pubkey],
      ),
    );
    await app.store.saveProfiles({_pubkey: const Profile(name: 'Dana')});
    await app.store.saveLogins({
      _pubkey: StoredLogin(
        PrivateKeyLogin(pubkey: _pubkey, privateKey: _secret),
        session: 't0ken',
      ),
    });
    final current = Nip01Event(
      pubkey: _pubkey,
      kind: 10002,
      tags: [
        ['r', 'wss://relay.example.com'],
      ],
      content: '',
    );
    app.relayLists.drafts[_pubkey] = [
      ListDraft(
        kind: RelayListKind.relays,
        current: current,
        list: withRelay(RelayListKind.relays, current, _pubkey, relays.inbox),
      ),
      ListDraft(
        kind: RelayListKind.dm,
        current: null,
        list: withRelay(RelayListKind.dm, null, _pubkey, relays.dm),
      ),
    ];
  });

  testWidgets('a member adds Cladonia to its lists from the home card', (
    tester,
  ) async {
    await app.start(tester);

    expect(find.text(_card), findsOneWidget);
    await tester.tap(find.text('Add Cladonia'));
    await tester.pumpAndSettle();
    expect(find.text('wss://relay.example.com'), findsOneWidget);
    expect(find.text(relays.inbox), findsOneWidget);
    expect(find.text('read, added'), findsOneWidget);
    expect(find.text(relays.dm), findsOneWidget);
    expect(find.textContaining('No list was found'), findsOneWidget);

    await tester.tap(find.text('Sign and publish'));
    await tester.pumpAndSettle();

    expect([
      for (final draft in app.relayLists.published) draft.kind,
    ], RelayListKind.values);
    expect(find.text(_card), findsNothing);
  });

  testWidgets('the Delivery screen offers it too', (tester) async {
    await app.start(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery'));
    await tester.pumpAndSettle();

    expect(find.text(_card), findsOneWidget);
    await tester.tap(find.text('Add Cladonia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign and publish'));
    await tester.pumpAndSettle();

    expect(app.relayLists.published, isNotEmpty);
    expect(find.text(_card), findsNothing);
  });

  testWidgets('a signer that refuses leaves the card', (tester) async {
    app.relayLists.failure = const PublishException(PublishFailure.signer);
    await app.start(tester);

    await tester.tap(find.text('Add Cladonia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign and publish'));
    await tester.pumpAndSettle();

    expect(find.text('Your signer refused or did not answer.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(_card), findsOneWidget);
  });

  testWidgets('the dialog says that the signer waits, and Cancel gives up', (
    tester,
  ) async {
    final signer = app.relayLists.signer = SlowSigner(_secret);
    await app.start(tester);
    await tester.tap(find.text('Add Cladonia'));
    await tester.pumpAndSettle();
    expect(find.text(_waiting), findsNothing);

    await tester.tap(find.text('Sign and publish'));
    await tester.pump();
    await tester.pump(const Duration(minutes: 5));
    expect(find.text(_waiting), findsOneWidget);
    signer.approve();
    await tester.pump();
    await tester.pump();
    expect(app.relayLists.published, hasLength(1));
    expect(find.text(_waiting), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(app.relayLists.published, hasLength(1));
    expect(find.text(_card), findsOneWidget);
  });

  testWidgets('a key without an account is not asked for its lists', (
    tester,
  ) async {
    page = {'account': null, 'invitations': [], 'request': null};
    await app.start(tester);

    expect(find.text(_card), findsNothing);
  });
}
