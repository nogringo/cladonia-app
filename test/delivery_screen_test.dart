import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'support/app_harness.dart';
import 'support/fake_server.dart';

final _alice = 'aa' * 32;

void main() {
  late AppHarness app;

  Future<void> open(WidgetTester tester) async {
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    await app.start(tester);
    await tester.tap(find.byTooltip('Delivery'));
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
    app.delivery.channel.value = Channel.connection;
    await tester.pumpAndSettle();

    expect(find.text(DateFormat.Hm('en').format(at)), findsOneWidget);
    expect(
      find.text('Its own connection to Cladonia, while the app runs'),
      findsOneWidget,
    );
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

    app.delivery.channel.value = Channel.unifiedpush;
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

    app.delivery.channel.value = Channel.connection;
    await tester.pumpAndSettle();

    expect(
      find.text('Its own connection to Cladonia, kept by a background service'),
      findsOneWidget,
    );
    expect(find.text('No UnifiedPush distributor'), findsOneWidget);
    expect(find.text('Find a distributor'), findsOneWidget);
    expect(find.text('Notifications may stop'), findsNothing);
  });
}
