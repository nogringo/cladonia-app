import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/opening/event_opener.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _alice = 'aa' * 32;
final _id = '02' * 32;
final _nevent = Nevent(eventId: _id).encode();

void main() {
  late AppHarness app;

  Future<void> start(WidgetTester tester) async {
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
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
              'keys': [_alice],
              'type': 'reply',
              'at': at,
              'id': _id,
              'name': 'Carol',
              'link': 'nostr:$_nevent',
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
  }

  Future<void> openScreen(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open in'));
    await tester.pumpAndSettle();
  }

  Future<void> backHome(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  setUp(() => app = AppHarness());

  testWidgets('lists the app for nostr: links and the clients of the Mac', (
    tester,
  ) async {
    app.nostrApp.installed = 'Damus';
    await start(tester);
    await openScreen(tester);

    expect(find.text('Damus'), findsOneWidget);
    expect(find.text('Opens nostr: links on this device'), findsOneWidget);
    expect(find.text('njump.me'), findsOneWidget);
    expect(find.text('web.example'), findsOneWidget);
    expect(find.text('App, or native.example'), findsOneWidget);
    expect(find.text('Phone only'), findsNothing);
    final selected = tester.widget<RadioGroup<OpenChoice>>(
      find.byType(RadioGroup<OpenChoice>),
    );
    expect(selected.groupValue, const SystemChoice());
  });

  testWidgets('a chosen client opens the events and messages of the list', (
    tester,
  ) async {
    await start(tester);
    await openScreen(tester);
    expect(find.text('Damus'), findsNothing);

    await tester.tap(find.text('Web client'));
    await tester.pumpAndSettle();
    expect(app.opener.choice, const ClientChoice('web'));
    expect(await app.store.openChoice(), {'kind': 'client', 'id': 'web'});

    await backHome(tester);
    await tester.tap(find.text('Carol replied'));
    await tester.tap(find.text('New private message'));
    await tester.pumpAndSettle();
    expect(app.launcher.launched, [
      Uri.parse('https://web.example/e/${Note(_id).encode()}'),
      Uri.parse('https://web.example/messages'),
    ]);
  });

  testWidgets('a custom link needs a placeholder for the event', (
    tester,
  ) async {
    await start(tester);
    await openScreen(tester);

    await tester.tap(find.text('Custom link'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(TextButton, 'Save');
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, 'https://mine.example/');
    await tester.pump();
    expect(tester.widget<TextButton>(save).onPressed, isNull);

    await tester.enterText(fields.first, 'https://mine.example/{hex}');
    await tester.enterText(fields.last, 'not a link');
    await tester.pump();
    expect(find.text('This is not a link.'), findsOneWidget);
    expect(tester.widget<TextButton>(save).onPressed, isNull);

    await tester.enterText(fields.last, '');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('https://mine.example/{hex}'), findsOneWidget);
    expect(
      app.opener.choice,
      const CustomChoice(event: 'https://mine.example/{hex}'),
    );

    await backHome(tester);
    await tester.tap(find.text('Carol replied'));
    await tester.tap(find.text('New private message'));
    await tester.pumpAndSettle();
    // A custom choice without a messages link leaves private messages alone.
    expect(app.launcher.launched, [Uri.parse('https://mine.example/$_id')]);
  });

  testWidgets('a custom link may name where articles open', (tester) async {
    await start(tester);
    await openScreen(tester);

    await tester.tap(find.text('Custom link'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(TextButton, 'Save');
    final article = find.widgetWithText(
      TextField,
      'Link to an article (optional)',
    );
    await tester.enterText(
      find.byType(TextField).first,
      'https://mine.example/{hex}',
    );
    await tester.enterText(article, 'https://mine.example/a/');
    await tester.pump();
    expect(tester.widget<TextButton>(save).onPressed, isNull);

    await tester.enterText(article, 'https://mine.example/a/{naddr}');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      app.opener.choice,
      const CustomChoice(
        event: 'https://mine.example/{hex}',
        article: 'https://mine.example/a/{naddr}',
      ),
    );
  });

  testWidgets('Android leaves the choice to the system', (tester) async {
    app = AppHarness(background: FakeBackground());
    await start(tester);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Open in'), findsNothing);
    expect(find.text('Profile pictures'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carol replied'));
    await tester.pumpAndSettle();
    expect(app.launcher.launched.single.toString(), 'nostr:$_nevent');
  });
}
