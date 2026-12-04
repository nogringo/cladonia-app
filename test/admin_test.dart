import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _secret = '02' * 32;
final _operator = Bip340Signer(_secret).publicKey;
final _asker = 'cd' * 32;
const _title = 'Access requests';
const _none = 'No request is waiting for an answer.';

Map<String, Object?> _row(int id, String state) => {
  'id': id,
  'pubkey': _asker,
  'message': 'A friend of Carol',
  'state': state,
  'created_at': 1796000000,
  'decided_at': state == 'pending' ? null : 1796100000,
};

Payload _requestPayload(String key) => Payload(
  version: 1,
  keys: [key],
  type: PayloadType.request,
  at: DateTime.utc(2026, 12, 4),
  author: _asker,
  content: 'A friend of Carol',
);

void main() {
  late AppHarness app;
  late bool operator;
  late List<Map<String, Object?>> pending;
  late List<Map<String, Object?>> decided;

  setUp(() async {
    app = AppHarness();
    pending = [_row(4, 'pending')];
    decided = [];
    operator = true;
    app.server
      ..on(
        'GET /api/account',
        (_) => json({
          'account': {'id': 1},
          'invitations': [],
          if (operator) 'operator': {'pending_requests': pending.length},
        }),
      )
      ..on(
        'GET /api/admin/requests',
        (_) => json({'pending': pending, 'decided': decided}),
      )
      ..on('GET /api/plan', (_) => json({'request_again_after_days': 30}));
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_operator],
      ),
    );
    await app.store.saveProfiles({_operator: const Profile(name: 'Olive')});
    app.profiles.profiles[_asker] = const Profile(name: 'Erin');
    await app.store.saveLogins({
      _operator: StoredLogin(
        PrivateKeyLogin(pubkey: _operator, privateKey: _secret),
        session: 't0ken',
      ),
    });
  });

  void answers(int id, String route, String state) =>
      app.server.on('POST /api/admin/requests/$id/$route', (_) {
        pending = [];
        decided = [_row(id, state)];
        return route == 'accept' ? json({'account': 9}) : empty();
      });

  Future<void> openFromCard(WidgetTester tester) async {
    await tester.tap(find.text('Answer'));
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
  }

  bool asked(String path) => app.server.requests.any((r) => r.url.path == path);

  testWidgets('an operator accepts a request from the home card', (
    tester,
  ) async {
    answers(4, 'accept', 'accepted');
    await app.start(tester);

    expect(find.text(_title), findsOneWidget);
    expect(find.text('A request waits for an answer.'), findsOneWidget);
    await openFromCard(tester);
    expect(find.text('Erin'), findsOneWidget);
    expect(find.text('A friend of Carol'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(asked('/api/admin/requests/4/accept'), isTrue);
    expect(find.text(_none), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.textContaining('Accepted on'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Answer'), findsNothing);
  });

  testWidgets('refusing asks first, with the delay before a new request', (
    tester,
  ) async {
    answers(4, 'refuse', 'refused');
    await app.start(tester);
    await openFromCard(tester);

    await tester.tap(find.text('Refuse'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Refuse this request? This key can send a new one after 30 days.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(asked('/api/admin/requests/4/refuse'), isFalse);

    await tester.tap(find.text('Refuse'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Refuse'),
      ),
    );
    await tester.pumpAndSettle();

    expect(asked('/api/admin/requests/4/refuse'), isTrue);
    expect(find.textContaining('Refused on'), findsOneWidget);
  });

  testWidgets('a request ended elsewhere says so and leaves the list', (
    tester,
  ) async {
    app.server.on('POST /api/admin/requests/4/accept', (_) {
      pending = [];
      decided = [_row(4, 'withdrawn')];
      return json({'error': 'no pending access request'}, status: 404);
    });
    await app.start(tester);
    await openFromCard(tester);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This request no longer waits for an answer: it was withdrawn or '
        'answered elsewhere.',
      ),
      findsOneWidget,
    );
    expect(find.text(_none), findsOneWidget);
    expect(find.textContaining('Withdrawn by its key on'), findsOneWidget);
  });

  testWidgets('settings lead to the requests even when none waits', (
    tester,
  ) async {
    pending = [];
    await app.start(tester);
    expect(find.text('Answer'), findsNothing);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('None waiting'), findsOneWidget);
    await tester.tap(find.text(_title));
    await tester.pumpAndSettle();

    expect(find.text(_none), findsOneWidget);
  });

  testWidgets('a key that is not an operator sees none of it', (tester) async {
    operator = false;
    await app.start(tester);

    expect(find.text('Answer'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text(_title), findsNothing);
    expect(asked('/api/admin/requests'), isFalse);
  });

  testWidgets('a new request shows on the home card', (tester) async {
    pending = [];
    await app.start(tester);
    expect(find.text('Answer'), findsNothing);

    pending = [_row(4, 'pending'), _row(5, 'pending')];
    app.admin.received(_requestPayload(_operator));
    await tester.pumpAndSettle();

    expect(find.text('2 requests wait for an answer.'), findsOneWidget);
  });

  testWidgets('a tap on a request notification opens the screen', (
    tester,
  ) async {
    await app.start(tester);

    expect(await app.adminTaps.take(_requestPayload(_operator)), isTrue);
    await tester.pumpAndSettle();

    expect(find.text('A friend of Carol'), findsOneWidget);
  });

  test('a key without a login here leaves the tap to the website', () async {
    expect(await app.adminTaps.take(_requestPayload('ef' * 32)), isFalse);
    expect(
      await app.adminTaps.take(
        Payload(
          version: 1,
          keys: [_operator],
          type: PayloadType.mention,
          at: DateTime.utc(2026, 12, 4),
        ),
      ),
      isFalse,
    );
  });
}
