import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/history/history_item.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _alice = 'aa' * 32;
const _code = 'Zm9vYmFyYmF6cXV4cXV1eA';
const _link = 'cladonia://pair?code=$_code&api=https%3A%2F%2Fcladonia.net';

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  void answerPairing() => app.server.on(
    'POST /api/device/pair',
    (_) => json({'device_id': 7, 'credential': 'secret', 'pubkey': _alice}),
  );

  Future<void> openPasteDialog(WidgetTester tester) async {
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste a pairing link'));
    await tester.pumpAndSettle();
  }

  testWidgets('without an account, the home screen offers to log in', (
    tester,
  ) async {
    await app.start(tester);

    expect(find.text('No account yet'), findsOneWidget);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Signer app'), findsNothing);
    expect(find.text('Remote signer'), findsOneWidget);
    expect(find.text('Private key'), findsOneWidget);
    expect(find.text('Or pair from cladonia.net'), findsOneWidget);
    expect(find.text('Scan a pairing code'), findsOneWidget);
    expect(find.text('Paste a pairing link'), findsOneWidget);
  });

  testWidgets('a pasted link pairs the device and shows the account', (
    tester,
  ) async {
    answerPairing();
    app.profiles.profiles[_alice] = const Profile(name: 'Alice');
    await app.start(tester);

    await openPasteDialog(tester);
    await tester.enterText(find.byType(TextField), 'not a link');
    await tester.pump();
    expect(find.text('This is not a Cladonia pairing link.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), _link);
    await tester.pump();
    expect(
      find.text('Connect this device to a key on cladonia.net?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Nothing in the last 7 days'), findsOneWidget);
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text(shortNpub(_alice)), findsOneWidget);
    expect(app.profiles.asked, [Uri.parse('https://cladonia.net')]);
    expect((await app.store.pairing())!.keys, [_alice]);
  });

  testWidgets('a copied pairing link is pasted at once', (tester) async {
    answerPairing();
    app.clipboard = '$_link\n';
    await app.start(tester);

    await openPasteDialog(tester);
    expect(find.text(_link), findsOneWidget);
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect((await app.store.pairing())!.keys, [_alice]);
  });

  testWidgets('a copied text that is not a pairing link is left out', (
    tester,
  ) async {
    app.clipboard = 'hello';
    await app.start(tester);

    await openPasteDialog(tester);

    expect(find.text('hello'), findsNothing);
    expect(find.text('This is not a Cladonia pairing link.'), findsNothing);
  });

  testWidgets('a link to another server warns before connecting', (
    tester,
  ) async {
    await app.start(tester);

    app.links.add(
      Uri.parse('cladonia://pair?code=$_code&api=https%3A%2F%2Fother.example'),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Connect this device to a key on other.example?'),
      findsOneWidget,
    );
    expect(find.textContaining('Connect only if you trust'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.server.requests, isEmpty);
  });

  testWidgets('an expired code says so and keeps the dialog open', (
    tester,
  ) async {
    app.server.on(
      'POST /api/device/pair',
      (_) => json({
        'error': 'this pairing code is unknown, used or expired',
      }, status: 404),
    );
    await app.start(tester);

    app.links.add(Uri.parse(_link));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(find.textContaining('This code expired'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(await app.store.pairing(), isNull);
  });

  testWidgets('a link that is not a pairing link is reported', (tester) async {
    await app.start(tester);

    app.links.add(Uri.parse('cladonia://pair?code=short'));
    await tester.pumpAndSettle();

    expect(find.text('This is not a Cladonia pairing link.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  Future<void> paired() async {
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    await app.store.saveProfiles({_alice: const Profile(name: 'Alice')});
  }

  testWidgets('an account can be removed from this device', (tester) async {
    await paired();
    app.server.on('DELETE /api/device/keys/$_alice', (_) => empty());
    await app.start(tester);
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);

    await tester.tap(find.byTooltip('Options for Alice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from this device'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Remove Alice from this device?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Alice'), findsNothing);
    expect(find.text('No account yet'), findsOneWidget);
    expect(await app.store.pairing(), isNull);
  });

  testWidgets('the last account can leave a server that cannot be reached', (
    tester,
  ) async {
    await paired();
    app.server.on(
      'DELETE /api/device/keys/$_alice',
      (_) => throw http.ClientException('Connection refused'),
    );
    await app.start(tester);
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Options for Alice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from this device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('cladonia.net cannot be reached. Remove Alice'),
      findsOneWidget,
    );
    await tester.tap(find.text('Remove anyway'));
    await tester.pumpAndSettle();

    expect(find.text('No account yet'), findsOneWidget);
    expect(await app.store.pairing(), isNull);
  });

  testWidgets('the home screen lists the notifications of every account', (
    tester,
  ) async {
    final bob = 'bb' * 32;
    await paired();
    await app.store.savePairing(
      (await app.store.pairing())!.withKeys([_alice, bob]),
    );
    final at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    app.server.on(
      'GET /api/device/notifications',
      (_) => json({
        'notifications': [
          {
            'id': 2,
            'created_at': at,
            'body': {
              'v': 1,
              'keys': [bob],
              'type': 'reply',
              'at': at,
              'id': '02' * 32,
              'name': 'Carol',
              'content': 'Nice note',
              'link': 'nostr:nevent1example',
            },
          },
          {
            'id': 1,
            'created_at': at - 60,
            'body': {
              'v': 1,
              'keys': [_alice],
              'type': 'dm',
              'at': at - 60,
              'id': '01' * 32,
            },
          },
        ],
      }),
    );

    await app.start(tester);

    expect(find.text('Carol replied'), findsOneWidget);
    expect(find.text('Nice note'), findsOneWidget);
    expect(find.text(shortNpub(bob)), findsOneWidget);
    expect(find.text('New private message'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Show older notifications'), findsNothing);
  });

  testWidgets('emails with one long subject still show their own text', (
    tester,
  ) async {
    const subject =
        'Re: [relaystr/ndk] Nostr connect with Amber, a subject long enough '
        'to fill two lines of the list on its own (Issue #511)';
    final at = DateTime.now();
    HistoryItem email(String id, String content) => HistoryItem(
      payload: Payload(
        version: 1,
        keys: [_alice],
        type: PayloadType.mail,
        at: at,
        id: id * 32,
        name: 'Leo',
        subject: subject,
        content: content,
        participants: [_alice, 'dd' * 32],
      ),
    );
    await paired();
    app.cache.items = [
      email('01', 'Assigned #511 to @nogringo.'),
      email('02', 'verification pending'),
    ];
    await app.start(tester);

    expect(find.text('Email from Leo'), findsNWidgets(2));
    expect(find.text(subject), findsNWidgets(2));
    expect(find.text('Assigned #511 to @nogringo.'), findsOneWidget);
    expect(find.text('verification pending'), findsOneWidget);
  });

  testWidgets('a notification in the list mutes its sender, with an undo', (
    tester,
  ) async {
    final carol = 'cc' * 32;
    await paired();
    final at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    app.server
      ..on(
        'GET /api/device/notifications',
        (_) => json({
          'notifications': [
            {
              'id': 1,
              'created_at': at,
              'body': {
                'v': 1,
                'keys': [_alice],
                'type': 'mention',
                'at': at,
                'id': '01' * 32,
                'thread': '02' * 32,
                'author': carol,
                'name': 'Carol',
              },
            },
          ],
        }),
      )
      ..on('POST /api/device/keys/$_alice/mutes', (_) => empty())
      ..on(
        'DELETE /api/device/keys/$_alice/mutes/account/$carol',
        (_) => empty(),
      );
    await app.start(tester);

    await tester.longPress(find.text('Carol mentioned you'));
    await tester.pumpAndSettle();
    expect(find.text('Mute this thread'), findsOneWidget);
    await tester.tap(find.text('Mute Carol'));
    await tester.pumpAndSettle();

    expect(app.server.bodyOf(app.server.requests.last), {
      'kind': 'account',
      'target': carol,
    });
    expect(find.text('Notifications from Carol are muted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.server.requests.last.method, 'DELETE');
  });

  testWidgets('Android warns while battery optimization can cut the '
      'connection', (tester) async {
    final background = FakeBackground();
    app = AppHarness(background: background);
    await paired();
    await app.start(tester);
    expect(find.text('Notifications may stop'), findsNothing);

    app.delivery.channel.value = Channel.connection;
    await tester.pumpAndSettle();
    expect(find.text('Notifications may stop'), findsOneWidget);
    await tester.tap(find.text('Allow in background'));
    expect(background.allowRequests, 1);

    background.optimized = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Notifications may stop'), findsNothing);

    background.optimized = true;
    app.delivery.channel.value = Channel.unifiedpush;
    await tester.pumpAndSettle();
    expect(find.text('Notifications may stop'), findsNothing);
  });

  testWidgets('the home screen speaks French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await app.start(tester);

    expect(find.text("Aucun compte pour l'instant"), findsOneWidget);
    expect(find.text('Se connecter'), findsOneWidget);
  });
}
