import 'package:cladonia/delivery/unified_push.dart';
import 'package:cladonia/desktop/desktop_shell.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _alice = 'aa' * 32;

class FakeLoginItem implements LoginItem {
  FakeLoginItem(this.state);

  bool? state;

  /// What macOS answers: false while it waits for the user's approval.
  bool approves = true;

  @override
  Future<bool?> enabled() async => state;

  @override
  Future<bool> setEnabled(bool enabled) async {
    final now = enabled && approves;
    state = now;
    return now;
  }
}

void main() {
  late AppHarness app;

  Future<void> paired() => app.store.savePairing(
    Pairing(
      origin: Uri.parse('https://cladonia.net'),
      deviceId: 7,
      credential: 'secret',
      keys: [_alice],
    ),
  );

  Future<void> open(WidgetTester tester, {LoginItem? loginItem}) async {
    await paired();
    await app.start(tester, loginItem: loginItem);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery'));
    await tester.pumpAndSettle();
  }

  testWidgets('a computer shows its connection and the last arrival', (
    tester,
  ) async {
    app = AppHarness();
    await open(tester);

    expect(find.text('None yet'), findsOneWidget);
    expect(find.text('Not chosen yet'), findsOneWidget);

    final at = DateTime.now();
    app.delivery.lastArrival.value = at;
    app.channels.channel.value = Channel.connection;
    await tester.pumpAndSettle();

    expect(find.text(DateFormat.jm('en').format(at)), findsOneWidget);
    expect(
      find.text('Its own connection to Cladonia, while the app runs'),
      findsOneWidget,
    );
  });

  testWidgets('a Mac opens at login when asked', (tester) async {
    final loginItem = FakeLoginItem(false);
    app = AppHarness();
    await open(tester, loginItem: loginItem);

    await tester.tap(find.text('Open at login'));
    await tester.pumpAndSettle();
    expect(loginItem.state, isTrue);

    loginItem.approves = false;
    await tester.tap(find.text('Open at login'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open at login'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
      reason: 'off until approved in System Settings',
    );
  });

  testWidgets('the login switch is there as the screen opens', (tester) async {
    app = AppHarness();
    await paired();
    await app.start(tester, loginItem: FakeLoginItem(true));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery'));
    final screen = find.text('Last notification received');
    for (var frame = 0; frame < 10 && screen.evaluate().isEmpty; frame++) {
      await tester.pump();
    }

    expect(screen, findsOneWidget);
    expect(find.text('Open at login'), findsOneWidget);
  });

  testWidgets('without login items, the switch does not show', (tester) async {
    app = AppHarness();
    await open(tester, loginItem: FakeLoginItem(null));

    expect(find.text('Open at login'), findsNothing);
  });

  testWidgets('a test is asked of the server, once a minute', (tester) async {
    app = AppHarness();
    var accepted = true;
    app.server.on(
      'POST /api/device/test',
      (_) => accepted
          ? empty(202)
          : json({'error': 'one test per minute'}, status: 429),
    );
    await open(tester);

    await tester.tap(find.text('Send a test notification'));
    await tester.pumpAndSettle();
    expect(
      find.text('Asked. It should arrive within seconds.'),
      findsOneWidget,
    );

    accepted = false;
    await tester.tap(find.text('Send a test notification'));
    await tester.pumpAndSettle();
    expect(
      find.text('One test per minute. Try again shortly.'),
      findsOneWidget,
    );
  });

  group('a test through UnifiedPush', () {
    late Map<String, Object?> device;
    late int asked;

    Future<void> sendTest(WidgetTester tester) async {
      app = AppHarness(
        background: FakeBackground()..optimized = false,
        distributor: FakeDistributor(),
      );
      await open(tester);
      app.channels.channel.value = Channel.unifiedpush;
      app.server
        ..on('POST /api/device/test', (_) => empty(202))
        ..on('GET /api/device', (_) {
          asked++;
          return json(device);
        });
      await tester.tap(find.text('Send a test notification'));
      await tester.pumpAndSettle();
    }

    Map<String, Object?> push(String outcome, [int? status]) => {
      'outcome': outcome,
      'status': status,
      'at': 1766300000,
    };

    final sent = find.text('Asked. It should arrive within seconds.');

    setUp(() {
      asked = 0;
      device = {
        'id': 7,
        'name': 'Pixel',
        'platform': 'android',
        'channel': 'unifiedpush',
        'endpoint': 'https://push.example/abc',
        'last_push': null,
        'keys': [_alice],
      };
    });

    testWidgets('waits for the server to know what became of it', (
      tester,
    ) async {
      await sendTest(tester);
      expect(sent, findsOneWidget);
      expect(asked, 0);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(sent, findsOneWidget);

      device['last_push'] = push('refused', 403);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(asked, 2);
      expect(sent, findsNothing);
      expect(find.textContaining('refused it (error 403)'), findsOneWidget);

      await tester.pump(const Duration(minutes: 2));
      expect(asked, 2);
    });

    for (final (outcome, status, text) in [
      ('accepted', 201, 'Accepted by the push server.'),
      ('failed', 503, 'after several tries (error 503)'),
      ('failed', null, 'did not answer'),
      ('refused', 410, 'no longer knows this device'),
    ]) {
      testWidgets('$outcome with $status', (tester) async {
        device['last_push'] = push(outcome, status);
        await sendTest(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(find.textContaining(text), findsOneWidget);
      });
    }

    testWidgets('goes nowhere without an address', (tester) async {
      device['endpoint'] = null;
      await sendTest(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('no longer knows this device'),
        findsOneWidget,
      );
    });

    testWidgets('stops asking when no answer comes', (tester) async {
      await sendTest(tester);
      for (var second = 0; second < 120; second++) {
        await tester.pump(const Duration(seconds: 1));
      }

      expect(asked, 8);
      expect(sent, findsOneWidget);
    });

    testWidgets('asks an older server once', (tester) async {
      device.remove('last_push');
      await sendTest(tester);
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();

      expect(asked, 1);
      expect(sent, findsOneWidget);
    });
  });

  testWidgets('Android names its distributor', (tester) async {
    final distributor = FakeDistributor()
      ..packages = ['io.heckel.ntfy']
      ..inUse = 'io.heckel.ntfy';
    final background = FakeBackground()
      ..appNames['io.heckel.ntfy'] = 'ntfy'
      ..optimized = false;
    app = AppHarness(background: background, distributor: distributor);
    await open(tester);

    app.channels.channel.value = Channel.unifiedpush;
    await tester.pumpAndSettle();

    expect(find.text('UnifiedPush, through ntfy'), findsOneWidget);
    expect(find.text('No UnifiedPush distributor'), findsNothing);
  });

  testWidgets('Android without a distributor says how to get one', (
    tester,
  ) async {
    final background = FakeBackground()..optimized = false;
    app = AppHarness(background: background, distributor: FakeDistributor());
    await open(tester);

    app.channels.channel.value = Channel.connection;
    await tester.pumpAndSettle();

    expect(
      find.text('Its own connection to Cladonia, kept by a background service'),
      findsOneWidget,
    );
    expect(find.text('No UnifiedPush distributor'), findsOneWidget);
    expect(find.text('Find a distributor'), findsOneWidget);
    expect(find.text('Notifications may stop'), findsNothing);
  });

  testWidgets('Android says why its distributor is not in use', (tester) async {
    final distributor = FakeDistributor()
      ..packages = ['io.heckel.ntfy']
      ..inUse = 'io.heckel.ntfy';
    final background = FakeBackground()
      ..appNames['io.heckel.ntfy'] = 'ntfy'
      ..optimized = false;
    app = AppHarness(background: background, distributor: distributor);
    await open(tester);

    app.channels.channel.value = Channel.connection;
    app.channels.distributorFailure.value = DistributorFailure.vapidRequired;
    await tester.pumpAndSettle();

    expect(
      find.text(
        'ntfy asks for a VAPID key, which Cladonia does not send. '
        'Another distributor can take its place.',
      ),
      findsOneWidget,
    );
    expect(find.text('No UnifiedPush distributor'), findsNothing);

    app.channels.distributorFailure.value = null;
    await tester.pumpAndSettle();
    expect(find.textContaining('VAPID'), findsNothing);
  });

  testWidgets('a warning already known is there as the screen opens', (
    tester,
  ) async {
    final background = FakeBackground()..optimized = false;
    app = AppHarness(background: background, distributor: FakeDistributor());
    await paired();
    await app.start(tester);
    app.channels.channel.value = Channel.connection;
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delivery'));
    final screen = find.text('Last notification received');
    for (var frame = 0; frame < 10 && screen.evaluate().isEmpty; frame++) {
      await tester.pump();
    }

    expect(screen, findsOneWidget);
    expect(find.text('No UnifiedPush distributor'), findsOneWidget);
  });
}
