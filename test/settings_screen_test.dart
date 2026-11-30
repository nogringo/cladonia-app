import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _alice = 'aa' * 32;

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
            'id': 1,
            'created_at': at,
            'body': {
              'v': 1,
              'keys': [_alice],
              'type': 'reply',
              'at': at,
              'id': '02' * 32,
              'name': 'Carol',
              'picture': 'https://example.com/carol.png',
            },
          },
        ],
      }),
    );
    await app.start(tester);
  }

  ImageProvider? avatarImage(WidgetTester tester) => tester
      .widget<CircleAvatar>(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Carol replied'),
          matching: find.byType(CircleAvatar),
        ),
      )
      .foregroundImage;

  setUp(() => app = AppHarness());

  testWidgets('turning pictures off stops loading them', (tester) async {
    await start(tester);
    expect(avatarImage(tester), isA<NetworkImage>());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Open in'), findsOneWidget);
    expect(find.text('njump'), findsOneWidget);
    await tester.tap(find.text('Profile pictures'));
    await tester.pumpAndSettle();
    expect(await app.store.showPictures(), isFalse);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(avatarImage(tester), isNull);
    expect(find.text('C'), findsOneWidget);
  });

  testWidgets('a language chosen applies at once, notifications too', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('System language'), findsOneWidget);

    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();

    expect(find.text('Réglages'), findsOneWidget);
    expect(find.text('Français'), findsOneWidget, reason: 'the row says it');
    expect(await app.store.language(), 'fr');
    await app.delivery.show(
      Payload.fromJson({
        'v': 1,
        'keys': [_alice],
        'type': 'reply',
        'at': 0,
        'id': '03' * 32,
        'name': 'Dave',
      }),
    );
    expect(app.notifier.shown.last.text.title, 'Dave a répondu');

    await tester.tap(find.text('Langue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Langue du système'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(await app.store.language(), isNull);
  });

  testWidgets('the language starts from what the device kept', (tester) async {
    await app.store.saveLanguage('fr');
    await start(tester);

    await tester.tap(find.byTooltip('Réglages'));
    await tester.pumpAndSettle();
    expect(find.text('Français'), findsOneWidget);
  });

  testWidgets('the switch starts from what the device kept', (tester) async {
    await app.store.saveShowPictures(false);
    await start(tester);
    expect(avatarImage(tester), isNull);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });
}
