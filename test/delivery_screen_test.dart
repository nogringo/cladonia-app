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
