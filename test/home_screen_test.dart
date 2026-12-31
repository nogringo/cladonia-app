import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/history/history_item.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/protocol/api.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';
import 'support/slow_signer.dart';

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

    Finder inTile(String title, String text) => find.descendant(
      of: find.widgetWithText(ListTile, title),
      matching: find.text(text),
    );
    expect(find.text('Nice note'), findsOneWidget);
    expect(inTile('Carol replied', shortNpub(bob)), findsOneWidget);
    expect(inTile('New private message', 'Alice'), findsOneWidget);
    expect(find.text('Show older notifications'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Alice'));
    await tester.pumpAndSettle();

    expect(find.text('Carol replied'), findsNothing);
    expect(
      inTile('New private message', 'Alice'),
      findsNothing,
      reason: 'the chip says whose they are',
    );
    await tester.tap(find.text('All accounts'));
    await tester.pumpAndSettle();
    expect(find.text('Carol replied'), findsOneWidget);
  });

  testWidgets('an account with nothing in the pages read offers the older '
      'ones, instead of saying it has nothing', (tester) async {
    final bob = 'bb' * 32;
    await paired();
    await app.store.savePairing(
      (await app.store.pairing())!.withKeys([_alice, bob]),
    );
    await app.store.saveProfiles({
      _alice: const Profile(name: 'Alice'),
      bob: const Profile(name: 'Bob'),
    });
    final at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Map<String, Object?> row(int id, String key, String name) => {
      'id': id,
      'created_at': at - (100 - id) * 60,
      'body': {
        'v': 1,
        'keys': [key],
        'type': 'reply',
        'at': at - (100 - id) * 60,
        'id': id.toRadixString(16).padLeft(64, '0'),
        'name': name,
        'link': 'nostr:nevent1example',
      },
    };
    final rows = [
      for (var id = 100; id > 50; id--) row(id, _alice, 'Carol'),
      row(50, bob, 'Dave'),
    ];
    app.server.on('GET /api/device/notifications', (request) {
      final before = int.tryParse(request.url.queryParameters['before'] ?? '');
      final limit = int.parse(request.url.queryParameters['limit']!);
      return json({
        'notifications': rows
            .where((row) => before == null || (row['id']! as int) < before)
            .take(limit)
            .toList(),
      });
    });
    await app.start(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing in the last 7 days'), findsNothing);

    await tester.tap(find.text('Show older notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Dave replied'), findsOneWidget);
    expect(find.text('Show older notifications'), findsNothing);
  });

  HistoryItem item(
    String id,
    PayloadType type, {
    required DateTime at,
    String? name,
    String? author,
    String? thread,
  }) => HistoryItem(
    payload: Payload(
      version: 1,
      keys: [_alice],
      type: type,
      at: at.toUtc(),
      id: id * 32,
      name: name,
      author: author,
      thread: thread,
      link: 'nostr:nevent1example',
    ),
  );

  testWidgets('reactions to one note make one row, which lists them on a '
      'tap', (tester) async {
    final now = DateTime.now();
    final note = '0f' * 32;
    await paired();
    app.cache.items = [
      for (final (id, name) in [
        ('01', 'Carol'),
        ('02', 'Dave'),
        ('03', 'Erin'),
      ])
        item(
          id,
          PayloadType.reaction,
          at: now,
          name: name,
          author: id * 32,
          thread: note,
        ),
    ];
    await app.start(tester);

    expect(find.text('Carol, Dave and 1 other reacted'), findsOneWidget);
    expect(find.text('Erin reacted'), findsNothing);

    await tester.longPress(find.text('Carol, Dave and 1 other reacted'));
    await tester.pumpAndSettle();
    expect(find.text('Mute this thread'), findsOneWidget);
    expect(find.textContaining('Mute Carol'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Carol, Dave and 1 other reacted'));
    await tester.pumpAndSettle();
    expect(find.text('Carol reacted'), findsOneWidget);
    expect(find.text('Erin reacted'), findsOneWidget);

    await tester.tap(find.text('Carol, Dave and 1 other reacted'));
    await tester.pumpAndSettle();
    expect(find.text('Erin reacted'), findsNothing);
  });

  testWidgets('the list has a heading for each day', (tester) async {
    final now = DateTime.now();
    final earlier = DateTime(now.year, now.month, now.day - 3, 12);
    await paired();
    app.cache.items = [
      item('01', PayloadType.reply, at: now, name: 'Carol'),
      item(
        '02',
        PayloadType.reply,
        at: DateTime(now.year, now.month, now.day - 1, 12),
        name: 'Dave',
      ),
      item('03', PayloadType.reply, at: earlier, name: 'Erin'),
    ];
    await app.start(tester);

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(
      find.text(DateFormat.MMMMEEEEd('en').format(earlier)),
      findsOneWidget,
    );
    expect(find.text(DateFormat.jm('en').format(now)), findsOneWidget);
  });

  testWidgets('what arrived since the user left shows as new, and opening '
      'the app clears the system notifications', (tester) async {
    final now = DateTime.now();
    await paired();
    await app.store.saveSeenUpTo(
      now.subtract(const Duration(minutes: 10)).toUtc(),
    );
    app.cache.items = [
      item('01', PayloadType.reply, at: now, name: 'Carol'),
      item(
        '02',
        PayloadType.reply,
        at: now.subtract(const Duration(minutes: 20)),
        name: 'Dave',
      ),
    ];
    await app.start(tester);

    Finder newIn(String title) => find.descendant(
      of: find.widgetWithText(ListTile, title),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == 'New',
      ),
    );
    expect(newIn('Carol replied'), findsOneWidget);
    expect(newIn('Dave replied'), findsNothing);
    final clears = app.notifier.clears;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(newIn('Carol replied'), findsNothing);
    expect(await app.store.seenUpTo(), now.toUtc());
    expect(app.notifier.clears, clears + 1);
    // The keys' other devices clear them too.
    final said = app.server.requests.lastWhere(
      (request) => request.url.path == '/api/device/seen',
    );
    expect(app.server.bodyOf(said), {
      'up_to': now.millisecondsSinceEpoch ~/ 1000,
    });
  });

  testWidgets('a custom emoji shows its image, or its shortcode without '
      'pictures', (tester) async {
    const url = 'https://example.com/purple.png';
    final reaction = item(
      '01',
      PayloadType.reaction,
      at: DateTime.now(),
      name: 'Levi',
      author: '01' * 32,
      thread: '0f' * 32,
    );
    await paired();
    app.cache.items = [
      HistoryItem(
        payload: reaction.payload.copyWith(
          content: ':purple:',
          emojis: {'purple': url},
        ),
      ),
    ];
    final image = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is NetworkImage &&
          (widget.image as NetworkImage).url == url,
    );
    await app.start(tester);
    expect(image, findsOneWidget);

    await app.store.saveShowPictures(false);
    await app.start(tester);
    expect(image, findsNothing);
    expect(find.text(':purple:'), findsOneWidget);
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

  testWidgets('an article shows its title, then the start of its text', (
    tester,
  ) async {
    await paired();
    app.cache.items = [
      HistoryItem(
        payload: Payload(
          version: 3,
          keys: [_alice],
          type: PayloadType.article,
          at: DateTime.now(),
          id: '01' * 32,
          author: 'dd' * 32,
          name: 'Lena',
          title: 'Why lichens grow slowly',
          content: '# Why lichens grow slowly\n\nThey are **two** organisms.',
          link: 'nostr:naddr1example',
        ),
      ),
    ];
    await app.start(tester);

    expect(find.text('Lena published an article'), findsOneWidget);
    expect(find.text('Why lichens grow slowly'), findsOneWidget);
    expect(find.text('They are two organisms.'), findsOneWidget);
  });

  testWidgets('a live shows its title, then its summary', (tester) async {
    await paired();
    app.cache.items = [
      HistoryItem(
        payload: Payload(
          version: 4,
          keys: [_alice],
          type: PayloadType.live,
          at: DateTime.now(),
          id: '01' * 32,
          author: 'dd' * 32,
          name: 'Lena',
          title: 'Lichen walk',
          content: 'Through the old forest',
          link: 'nostr:naddr1example',
        ),
      ),
    ];
    await app.start(tester);

    expect(find.text('Lena went live'), findsOneWidget);
    expect(find.text('Lichen walk'), findsOneWidget);
    expect(find.text('Through the old forest'), findsOneWidget);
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
    // Paired from the website: nothing here signs for the key, which the
    // trash does not need.
    expect(find.text('Remove from inbox'), findsOneWidget);
    expect(find.text('Report as spam'), findsNothing);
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

  testWidgets('a private message in the list is deleted after a '
      'confirmation, with an undo', (tester) async {
    final bob = 'bb' * 32;
    await paired();
    app.cache.items = [
      HistoryItem(
        payload: Payload(
          version: 1,
          keys: [_alice],
          type: PayloadType.dm,
          at: DateTime.now(),
          id: '01' * 32,
          author: bob,
          name: 'Bob',
          content: 'Win 100,000 euros at https://example.com',
          participants: [_alice, bob],
          wrapped: true,
        ),
      ),
    ];
    await app.start(tester);

    await tester.longPress(find.text('Private message from Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Mute Bob'), findsOneWidget);
    await tester.tap(find.text('Delete this message'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this message?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(app.moderation.deleted.single.id, '01' * 32);
    expect(find.text('Private message from Bob'), findsNothing);
    expect(find.text('Moved to your trash on Cladonia'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(app.moderation.restored.single.id, '01' * 32);
    expect(find.text('Private message from Bob'), findsOneWidget);
  });

  group('a deletion that a signer app signs', () {
    late SlowSigner signer;
    const waiting = 'Waiting for your signer. Approve the request there.';

    Future<void> confirm(WidgetTester tester) async {
      signer = app.moderation.signer = SlowSigner('01' * 32);
      await paired();
      await app.store.saveLogins({
        _alice: StoredLogin(SignerAppLogin(pubkey: _alice)),
      });
      app.cache.items = [
        HistoryItem(
          payload: Payload(
            version: 1,
            keys: [_alice],
            type: PayloadType.dm,
            at: DateTime.now(),
            id: '01' * 32,
            author: 'bb' * 32,
            name: 'Bob',
            content: 'Win 100,000 euros at https://example.com',
            participants: [_alice, 'bb' * 32],
            wrapped: true,
          ),
        ),
      ];
      await app.start(tester);
      await tester.longPress(find.text('Private message from Bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete this message'));
      await tester.pumpAndSettle();
      expect(find.text(waiting), findsNothing);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pump();
      await tester.pump(const Duration(minutes: 5));
      expect(find.text(waiting), findsOneWidget);
    }

    testWidgets('waits for the approval', (tester) async {
      await confirm(tester);
      expect(app.moderation.deleted, isEmpty);

      signer.approve();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(app.moderation.deleted, hasLength(1));
      expect(find.text('Private message from Bob'), findsNothing);
      expect(find.text('Moved to your trash on Cladonia'), findsOneWidget);
    });

    testWidgets('is given up with Cancel, or by closing the dialog', (
      tester,
    ) async {
      await confirm(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Private message from Bob'), findsOneWidget);

      await tester.longPress(find.text('Private message from Bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete this message'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pump();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
      expect(app.moderation.deleted, isEmpty);
      expect(find.text('Private message from Bob'), findsOneWidget);
    });

    testWidgets('says when the signer refuses', (tester) async {
      await confirm(tester);
      signer.refuse();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('Your signer did not sign the deletion.'),
        findsOneWidget,
      );
      expect(find.text('Private message from Bob'), findsOneWidget);
    });
  });

  testWidgets('a reply in the list leaves at once, and an undo says when it '
      'cannot come back', (tester) async {
    await paired();
    app.cache.items = [
      HistoryItem(
        payload: Payload(
          version: 1,
          keys: [_alice],
          type: PayloadType.reply,
          at: DateTime.now(),
          id: '01' * 32,
          thread: '02' * 32,
          author: 'bb' * 32,
          name: 'Bob',
          content: 'Win 100,000 euros at https://example.com',
        ),
      ),
    ];
    await app.start(tester);

    await tester.longPress(find.text('Bob replied'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from inbox'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(app.moderation.removed.single.id, '01' * 32);
    expect(find.text('Bob replied'), findsNothing);
    app.moderation.failure = const ApiException(409, 'the inbox quota is full');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not bring it back: your inbox on Cladonia is full.'),
      findsOneWidget,
    );
    expect(find.text('Bob replied'), findsNothing);
  });

  testWidgets('a reply in the list is reported as spam after a confirmation', (
    tester,
  ) async {
    await paired();
    await app.store.saveLogins({
      _alice: StoredLogin(
        PrivateKeyLogin(pubkey: _alice, privateKey: 'cd' * 32),
      ),
    });
    app.cache.items = [
      HistoryItem(
        payload: Payload(
          version: 1,
          keys: [_alice],
          type: PayloadType.reply,
          at: DateTime.now(),
          id: '01' * 32,
          thread: '02' * 32,
          author: 'bb' * 32,
          name: 'Bob',
          content: 'Win 100,000 euros at https://example.com',
        ),
      ),
    ];
    await app.start(tester);

    await tester.longPress(find.text('Bob replied'));
    await tester.pumpAndSettle();
    expect(find.text('Remove from inbox'), findsOneWidget);
    await tester.tap(find.text('Report as spam'));
    await tester.pumpAndSettle();
    expect(find.textContaining('notifications from Bob are muted'), findsOne);
    await tester.tap(find.widgetWithText(TextButton, 'Report'));
    await tester.pumpAndSettle();

    expect(app.moderation.reported.single.id, '01' * 32);
    expect(find.text('Bob replied'), findsNothing);
  });

  testWidgets('Android warns while battery optimization can cut the '
      'connection', (tester) async {
    final background = FakeBackground();
    app = AppHarness(background: background);
    await paired();
    await app.start(tester);
    expect(find.text('Notifications may stop'), findsNothing);

    app.channels.channel.value = Channel.connection;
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
    app.channels.channel.value = Channel.unifiedpush;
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
