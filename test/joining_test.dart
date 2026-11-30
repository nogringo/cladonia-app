import 'dart:convert';

import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _secret = '01' * 32;
final _pubkey = Bip340Signer(_secret).publicKey;
final _sponsor = 'cd' * 32;
const _card = 'Dana is not on Cladonia yet';
const _emptyHistory = 'Nothing in the last 7 days';

Map<String, Object?> _request(String state, {int? againFrom}) => {
  'state': state,
  'message': 'A friend of Carol',
  'created_at': 1796000000,
  'decided_at': state == 'pending' ? null : 1796100000,
  'again_from': againFrom,
};

void main() {
  late AppHarness app;
  late Map<String, Object?> page;

  setUp(() async {
    app = AppHarness();
    page = {'account': null, 'invitations': [], 'request': null};
    app.server.on(
      'GET /api/account',
      (request) => request.headers['cookie'] == 'cladonia_session=t0ken'
          ? json(page)
          : json({'error': 'no session'}, status: 401),
    );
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
  });

  Future<void> openJoining(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
    expect(find.text('Join Cladonia'), findsOneWidget);
  }

  testWidgets('a key without an account asks for one, then withdraws', (
    tester,
  ) async {
    app.server.on('POST /api/request', (request) {
      page = {...page, 'request': _request('pending')};
      return json(page['request'], status: 201);
    });
    app.server.on('DELETE /api/request', (_) {
      page = {...page, 'request': _request('withdrawn')};
      return empty();
    });
    await app.start(tester);

    expect(find.text(_card), findsOneWidget);
    expect(
      find.text("Ask for an account, or wait for a member's invitation."),
      findsOneWidget,
    );
    expect(find.text(_emptyHistory), findsNothing);
    await openJoining(tester, 'Ask for an account');
    await tester.tap(find.text('Send the request'));
    await tester.pump();
    expect(find.text('Write a few words first.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  A friend of Carol ');
    await tester.tap(find.text('Send the request'));
    await tester.pumpAndSettle();

    final sent = app.server.requests.lastWhere(
      (request) => request.url.path == '/api/request',
    );
    expect(jsonDecode(sent.body), {'message': 'A friend of Carol'});
    expect(find.textContaining('Your request was sent on'), findsOneWidget);
    expect(find.text('A friend of Carol'), findsOneWidget);

    await tester.tap(find.text('Withdraw the request'));
    await tester.pumpAndSettle();
    expect(find.text('Send the request'), findsOneWidget);
  });

  testWidgets('an accepted invitation opens the account', (tester) async {
    page = {
      ...page,
      'invitations': [
        {'account': 5, 'sponsor': _sponsor, 'created_at': 1796000000},
      ],
    };
    app.profiles.profiles[_sponsor] = const Profile(name: 'Carol');
    app.server.on('POST /api/invitations/5/accept', (_) {
      page = {
        'account': {'id': 9},
        'invitations': [],
      };
      return empty();
    });
    await app.start(tester);

    expect(find.text('An invitation is waiting for you.'), findsOneWidget);
    await openJoining(tester, 'Join');
    expect(find.text('Carol invites you'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Cladonia'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text(_card), findsNothing);
  });

  testWidgets('a refused key sees when it can ask again', (tester) async {
    page = {...page, 'request': _request('refused', againFrom: 1898000000)};
    await app.start(tester);

    expect(find.text('Your request was refused.'), findsOneWidget);
    await openJoining(tester, 'Join');

    expect(find.textContaining('You can ask again from'), findsOneWidget);
    expect(find.text('Send the request'), findsNothing);
  });

  testWidgets('the accounts list sends a key without an account to joining', (
    tester,
  ) async {
    await app.start(tester);
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();

    expect(find.text('Not on Cladonia yet'), findsOneWidget);
    await tester.tap(find.text('Dana'));
    await tester.pumpAndSettle();
    expect(find.text('Join Cladonia'), findsOneWidget);
  });

  testWidgets('a welcome notification takes the card away', (tester) async {
    await app.start(tester);
    expect(find.text(_card), findsOneWidget);

    page = {
      'account': {'id': 9},
      'invitations': [],
    };
    app.joining.received(
      Payload(
        version: 1,
        keys: [_pubkey],
        type: PayloadType.welcome,
        at: DateTime.utc(2026, 12),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_card), findsNothing);
    expect(find.text(_emptyHistory), findsOneWidget);
  });

  testWidgets('a key paired from the website is not asked about', (
    tester,
  ) async {
    await app.store.saveLogins({});
    await app.start(tester);

    expect(find.text(_card), findsNothing);
    expect(
      app.server.requests.where((r) => r.url.path == '/api/account'),
      isEmpty,
    );
  });
}
