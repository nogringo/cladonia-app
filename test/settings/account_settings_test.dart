import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _alice = 'aa' * 32;
final _bob = 'bb' * 32;
final _thread = '02' * 32;

const _defaults = {
  'replies': true,
  'mentions': true,
  'reactions': false,
  'reposts': false,
  'zaps': true,
  'direct_messages': true,
  'senders': 'trusted',
  'max_p_tags': 20,
};

void main() {
  late AppHarness app;
  late List<Map<String, Object?>> mutes;
  late List<Map<String, Object?>> devices;

  setUp(() async {
    app = AppHarness();
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    await app.store.saveProfiles({_alice: const Profile(name: 'Alice')});
    app.profiles.profiles[_bob] = const Profile(name: 'Bob');
    mutes = [
      {'kind': 'account', 'target': _bob, 'created_at': 1764500000},
      {'kind': 'thread', 'target': _thread, 'created_at': 1764500100},
    ];
    final seen = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    devices = [
      {
        'id': 9,
        'name': 'Pixel 9',
        'platform': 'android',
        'channel': 'unifiedpush',
        'paired_at': seen - 86400,
        'seen_at': seen,
      },
      {
        'id': 7,
        'name': 'Mac',
        'platform': 'macos',
        'channel': 'connection',
        'paired_at': seen - 2 * 86400,
        'seen_at': seen,
      },
    ];
    app.server
      ..on(
        'GET /api/device/keys/$_alice/devices',
        (_) => json({'devices': devices}),
      )
      ..on('GET /api/device/keys/$_alice/settings', (_) => json(_defaults))
      ..on(
        'PUT /api/device/keys/$_alice/settings',
        (request) => http.Response(request.body, 200),
      )
      ..on('GET /api/device/keys/$_alice/mutes', (_) => json({'mutes': mutes}));
  });

  List<Map<String, Object?>> saved() => [
    for (final request in app.server.requests)
      if (request.method == 'PUT') app.server.bodyOf(request),
  ];

  Future<void> open(WidgetTester tester) async {
    // Tall enough to show the whole screen.
    tester.view
      ..physicalSize = const Size(800, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await app.start(tester);
    await tester.tap(find.byTooltip('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
  }

  testWidgets('an account shows its settings and its mutes', (tester) async {
    await open(tester);

    expect(
      find.text('These settings apply to every device of this account.'),
      findsOneWidget,
    );
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
      isTrue,
    );
    expect(find.text('Up to 20 tagged accounts'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Thread'), findsOneWidget);
  });

  testWidgets('a switch saves the settings at once', (tester) async {
    await open(tester);

    await tester.tap(find.text('Reactions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('People you follow'));
    await tester.pumpAndSettle();

    expect(saved(), [
      {..._defaults, 'reactions': true},
      {..._defaults, 'reactions': true, 'senders': 'follows'},
    ]);
  });

  const watched = {
    'articles': 'Articles from accounts you follow',
    'lives': 'Lives from accounts you follow',
  };

  testWidgets('articles and lives have a switch once the server watches them', (
    tester,
  ) async {
    await open(tester);
    for (final label in watched.values) {
      expect(find.text(label), findsNothing);
    }
    await tester.tap(find.text('Reactions'));
    await tester.pumpAndSettle();
    expect(saved().single, {..._defaults, 'reactions': true});
  });

  for (final MapEntry(key: setting, value: label) in watched.entries) {
    testWidgets('the $setting switch saves like the others', (tester) async {
      app.server.on(
        'GET /api/device/keys/$_alice/settings',
        (_) => json({..._defaults, 'articles': true, 'lives': true}),
      );
      await open(tester);

      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(saved(), [
        {..._defaults, 'articles': true, 'lives': true, setting: false},
      ]);
      final changed = find.ancestor(
        of: find.text(label),
        matching: find.byType(SwitchListTile),
      );
      expect(tester.widget<SwitchListTile>(changed).value, isFalse);
    });
  }

  testWidgets('a change the server cannot store is undone', (tester) async {
    app.server.on(
      'PUT /api/device/keys/$_alice/settings',
      (_) => json({'error': 'down'}, status: 503),
    );
    await open(tester);

    await tester.tap(find.text('Reactions'));
    await tester.pumpAndSettle();

    final reactions = find.ancestor(
      of: find.text('Reactions'),
      matching: find.byType(SwitchListTile),
    );
    expect(tester.widget<SwitchListTile>(reactions).value, isFalse);
    expect(
      find.text('The change could not be saved. Check the connection.'),
      findsOneWidget,
    );
  });

  testWidgets('the limit of tagged accounts is checked before saving', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.text('Up to 20 tagged accounts'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0');
    await tester.pumpAndSettle();
    expect(find.text('From 1 to 10,000'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
          .enabled,
      isFalse,
    );
    await tester.enterText(find.byType(TextField), '50');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved(), [
      {..._defaults, 'max_p_tags': 50},
    ]);
    expect(find.text('Up to 50 tagged accounts'), findsOneWidget);
  });

  testWidgets('a mute can be undone from the settings', (tester) async {
    app.server.on(
      'DELETE /api/device/keys/$_alice/mutes/account/$_bob',
      (_) => empty(),
    );
    await open(tester);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Bob'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('Unmute'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bob'), findsNothing);
    expect(find.text('Thread'), findsOneWidget);
    expect(
      app.server.requests.last.url.path,
      '/api/device/keys/$_alice/mutes/account/$_bob',
    );
  });

  testWidgets('the devices of the account show this one first', (tester) async {
    await open(tester);

    final mac = tester.getTopLeft(find.text('Mac'));
    final pixel = tester.getTopLeft(find.text('Pixel 9'));
    expect(mac.dy, lessThan(pixel.dy));
    expect(find.text('This device'), findsOneWidget);
    expect(find.textContaining('Last active: '), findsOneWidget);
    // This device leaves an account from the list of accounts instead.
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Mac'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('Remove'),
      ),
      findsNothing,
    );
  });

  testWidgets('another device can be removed from the account', (tester) async {
    app.server.on('DELETE /api/device/keys/$_alice/devices/9', (_) => empty());
    await open(tester);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Pixel 9'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('Remove'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Remove Pixel 9 from this account?'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Remove').last);
    await tester.pumpAndSettle();

    expect(find.text('Pixel 9'), findsNothing);
    expect(app.server.requests.last.method, 'DELETE');
  });

  testWidgets('a device the server cannot remove comes back', (tester) async {
    app.server.on(
      'DELETE /api/device/keys/$_alice/devices/9',
      (_) => json({'error': 'down'}, status: 503),
    );
    await open(tester);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Pixel 9'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('Remove'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Remove').last);
    await tester.pumpAndSettle();

    expect(find.text('Pixel 9'), findsOneWidget);
    expect(
      find.text('The device could not be removed. Try again later.'),
      findsOneWidget,
    );
  });

  testWidgets('settings that cannot be loaded offer to try again', (
    tester,
  ) async {
    app.server.on(
      'GET /api/device/keys/$_alice/settings',
      (_) => json({'error': 'down'}, status: 503),
    );
    await open(tester);

    expect(
      find.text('The settings could not be loaded. Check the connection.'),
      findsOneWidget,
    );
    app.server.on(
      'GET /api/device/keys/$_alice/settings',
      (_) => json(_defaults),
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Up to 20 tagged accounts'), findsOneWidget);
  });
}
