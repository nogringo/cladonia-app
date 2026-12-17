import 'package:cladonia/login/key_login.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_signer/dostr_signer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _secret = '01' * 32;
final _pubkey = Bip340Signer(_secret).publicKey;

// NIP-49's example.
const _ncryptsec =
    'ncryptsec1qgg9947rlpvqu76pj5ecreduf9jxhselq2nae2kghhvd5g7dgjtcxfqtd67p9m0w57lspw8gsq6yphnm8623nsl8xn9j4jdzz84zm3frztj3z7s35vpzmqf6ksu8r89qk5z2zxfmu5gv8th8wclt0h4p';

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  void answerLogin({int codeStatus = 200}) {
    app.server.on(
      'POST /api/session',
      (_) => http.Response(
        '{"pubkey":"$_pubkey"}',
        200,
        headers: {'set-cookie': 'cladonia_session=t0ken; Path=/api'},
      ),
    );
    app.server.on(
      'POST /api/devices/pairing',
      (_) => codeStatus == 200
          ? json({'code': 'Zm9vYmFyYmF6cXV4cXV1eA'})
          : json({'error': 'no account'}, status: codeStatus),
    );
    app.server.on(
      'POST /api/device/pair',
      (_) => json({'device_id': 7, 'credential': 'secret', 'pubkey': _pubkey}),
    );
    app.server.on('DELETE /api/session', (_) => empty());
  }

  Future<void> choose(WidgetTester tester, String way) async {
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(way));
    await tester.pumpAndSettle();
  }

  // The test font is wider than the app's, and the dialog scrolls at 800x600.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  // Its spinner never settles while it waits for a signer.
  Future<void> openRemoteSigner(WidgetTester tester) async {
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remote signer'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openBunker(WidgetTester tester) async {
    await openRemoteSigner(tester);
    await tapVisible(tester, find.text('I have a bunker address'));
  }

  Finder inDialog(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

  Future<void> expectPaired() async {
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Nothing in the last 7 days'), findsOneWidget);
    expect((await app.store.pairing())!.keys, [_pubkey]);
    expect((await app.store.logins())[_pubkey]!.session, 't0ken');
  }

  testWidgets('an nsec logs in and pairs its key', (tester) async {
    answerLogin();
    await app.start(tester);
    await choose(tester, 'Private key');

    await tester.enterText(find.byType(TextField), 'npub1nope');
    await tester.tap(inDialog('Log in'));
    await tester.pump();
    expect(
      find.text('This is not an nsec or an ncryptsec key.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), Nsec(_secret).encode());
    await tester.tap(inDialog('Log in'));
    await tester.pumpAndSettle();

    await expectPaired();
    expect((await app.store.logins())[_pubkey]!.login, isA<PrivateKeyLogin>());
  });

  testWidgets('on desktop the ways to log in open in a dialog', (tester) async {
    answerLogin();
    await app.start(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Private key'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), Nsec(_secret).encode());
    await tester.tap(inDialog('Log in'));
    await tester.pumpAndSettle();

    await expectPaired();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('an ncryptsec asks for its password', (tester) async {
    await app.start(tester);
    await choose(tester, 'Private key');

    expect(find.text('Password of the ncryptsec'), findsNothing);
    await tester.enterText(find.byType(TextField), _ncryptsec);
    await tester.pump();

    expect(find.text('Password of the ncryptsec'), findsOneWidget);
  });

  testWidgets('a key without an account is told so, and nothing stays', (
    tester,
  ) async {
    answerLogin(codeStatus: 403);
    await app.start(tester);
    await choose(tester, 'Private key');

    await tester.enterText(find.byType(TextField), Nsec(_secret).encode());
    await tester.tap(inDialog('Log in'));
    await tester.pumpAndSettle();

    expect(
      find.text('This key has no open account on Cladonia.'),
      findsOneWidget,
    );
    expect(
      app.server.requests.where((r) => r.method == 'DELETE'),
      hasLength(1),
    );
    expect(await app.store.pairing(), isNull);
    expect(await app.store.logins(), isEmpty);
  });

  testWidgets('the code opens in a signer app only when one takes it', (
    tester,
  ) async {
    await app.start(tester);
    await openRemoteSigner(tester);
    expect(inDialog('Open in a signer app'), findsNothing);

    await tester.tap(inDialog('Cancel'));
    await tester.pumpAndSettle();
    app.signers.nostrConnectOpens = true;
    await openRemoteSigner(tester);
    expect(inDialog('Open in a signer app'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a remote signer that answers the code logs in', (tester) async {
    answerLogin();
    await app.start(tester);
    await openRemoteSigner(tester);

    expect(find.text('Waiting for your signer...'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    app.signers.accept(app.signers.invitations.single, keyLogin(_secret));
    await tester.pumpAndSettle();

    await expectPaired();
  });

  testWidgets('a bunker address logs in', (tester) async {
    answerLogin();
    app.signers.next = keyLogin(_secret);
    await app.start(tester);
    await openBunker(tester);

    await tester.enterText(find.byType(TextField), 'nostrconnect://nope');
    await tapVisible(tester, inDialog('Connect'));
    expect(find.text('This is not a bunker:// address.'), findsOneWidget);

    const bunker = 'bunker://abc?relay=wss%3A%2F%2Frelay.example';
    await tester.enterText(find.byType(TextField), bunker);
    await tapVisible(tester, inDialog('Connect'));
    await tester.pumpAndSettle();

    expect(app.signers.bunkerUrls, [bunker]);
    await expectPaired();
  });

  testWidgets('a signer app shows only once installed, and logs in', (
    tester,
  ) async {
    answerLogin();
    app.signers
      ..signerAppInstalled = true
      ..next = keyLogin(_secret);
    await app.start(tester);

    await choose(tester, 'Signer app');
    await tester.pumpAndSettle();

    await expectPaired();
  });

  testWidgets('a signer app that refuses says so', (tester) async {
    app.signers
      ..signerAppInstalled = true
      ..next = SignerRequestRejectedException();
    await app.start(tester);

    await choose(tester, 'Signer app');
    await tester.pumpAndSettle();

    expect(find.text('Your signer refused the login.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('No account yet'), findsOneWidget);
    expect(app.server.requests, isEmpty);
  });

  testWidgets('a remote signer that refuses gives its reason', (tester) async {
    app.signers.next = SignerRequestRejectedException(
      originalMessage: 'Permission denied for sign_event:27235',
    );
    await app.start(tester);
    await openBunker(tester);

    await tester.enterText(find.byType(TextField), 'bunker://abc');
    await tapVisible(tester, inDialog('Connect'));

    expect(
      find.text(
        'Your signer refused the login: Permission denied for sign_event:27235',
      ),
      findsOneWidget,
    );
    expect(app.server.requests, isEmpty);
  });
}
