import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cladonia/delivery/channel_controller.dart';
import 'package:cladonia/delivery/push_connection.dart';
import 'package:cladonia/delivery/unified_push.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_server.dart';

final _alice = 'ab' * 32;

void main() {
  late AppHarness app;
  late ChannelController channels;
  final opened = <Pairing>[];
  final messages = <Uint8List>[];
  late int pairings;
  late int catchUps;
  late void Function(Uint8List) receive;
  late void Function() drop;

  PushConnection connect(
    Pairing pairing, {
    required void Function(Uint8List) onMessage,
    required void Function() onDropped,
  }) {
    opened.add(pairing);
    receive = onMessage;
    drop = onDropped;
    return PushConnection(
      url: Uri.parse('ws://unused'),
      credential: pairing.credential,
      onMessage: onMessage,
      connect: (_, _) => Completer<WebSocket>().future,
    );
  }

  ChannelController channelsFor({
    FakeDistributor? distributor,
    FakeBackground? background,
  }) => ChannelController(
    accounts: app.accounts,
    device: app.device,
    onMessage: (message) async => messages.add(message),
    connectionFor: connect,
    distributor: distributor,
    background: background,
    endpointWait: const Duration(milliseconds: 20),
    catchUpDelay: Duration.zero,
    onCatchUp: () async => catchUps++,
    onPaired: () => pairings++,
  );

  setUp(() {
    opened.clear();
    messages.clear();
    pairings = 0;
    catchUps = 0;
    app = AppHarness();
    channels = channelsFor();
  });

  tearDown(() => channels.stop());

  Future<void> paired() async {
    await app.store.savePairing(
      Pairing(
        origin: Uri.parse('https://cladonia.net'),
        deviceId: 7,
        credential: 'secret',
        keys: [_alice],
      ),
    );
    await app.accounts.load();
    // The check with the server that loading starts.
    await pumpEventQueue();
  }

  test('nothing connects while no key is paired', () async {
    await app.accounts.load();
    await channels.start();
    await pumpEventQueue();
    expect(opened, isEmpty);
    expect(pairings, 0);
  });

  test('a paired device connects and reports its pairing', () async {
    await paired();
    await channels.start();
    await pumpEventQueue();
    expect(opened.single.credential, 'secret');
    expect(pairings, 1);
  });

  test('what the connection receives is handed over', () async {
    await paired();
    await channels.start();
    await pumpEventQueue();

    receive(Uint8List.fromList([1, 2, 3]));
    await pumpEventQueue();

    expect(messages.single, [1, 2, 3]);
  });

  test('a drop checks whether the server still knows the device', () async {
    await paired();
    app.server.on(
      'GET /api/device',
      (_) => json({'error': 'unknown device credential'}, status: 401),
    );
    await channels.start();
    await pumpEventQueue();

    drop();
    await pumpEventQueue();

    expect(app.accounts.pairing, isNull);
    expect(channels.connection, isNull);
  });

  test('each connection looks for what was missed without it', () async {
    await paired();
    await channels.start();
    await pumpEventQueue();
    expect(catchUps, 0);

    channels.connection!.state.value = PushState.connected;
    await pumpEventQueue();
    expect(catchUps, 1);

    channels.connection!.state.value = PushState.waiting;
    channels.connection!.state.value = PushState.connected;
    await pumpEventQueue();
    expect(catchUps, 2);
  });

  group('on Android', () {
    const endpoint = 'https://ntfy.example/upAbc';
    late FakeDistributor distributor;
    late FakeBackground background;

    setUp(() {
      distributor = FakeDistributor();
      background = FakeBackground();
      channels = channelsFor(distributor: distributor, background: background);
      app.server.on('PUT /api/device', (_) => empty());
    });

    List<Map<String, Object?>> registrations() => [
      for (final request in app.server.requests)
        if (request.method == 'PUT' && request.url.path == '/api/device')
          app.server.bodyOf(request),
    ];

    Future<void> withEndpoint() async {
      distributor
        ..packages = ['io.heckel.ntfy']
        ..available = true;
      await paired();
      await channels.start();
      await pumpEventQueue();
      distributor.endpoint(endpoint);
      await pumpEventQueue();
    }

    test('the last channel and its risks are known once started', () async {
      await paired();
      await channels.start();

      expect(channels.channel.value, Channel.connection);
      expect(channels.risks.value, (
        batteryOptimized: true,
        noDistributor: true,
      ));
    });

    test('without a distributor, the service keeps the connection', () async {
      await paired();
      await channels.start();
      await pumpEventQueue();

      expect(background.running, isTrue);
      expect(opened, isEmpty, reason: 'the service connects, not the app');
      expect(channels.channel.value, Channel.connection);
      expect(registrations(), isEmpty, reason: 'the server knows it already');
    });

    test('an endpoint from the distributor replaces the connection', () async {
      background.running = true;
      await withEndpoint();

      expect(distributor.registrations, 1);
      expect(registrations().single['channel'], 'unifiedpush');
      expect(registrations().single['endpoint'], endpoint);
      expect(channels.channel.value, Channel.unifiedpush);
      expect(background.running, isFalse);
      expect(opened, isEmpty);
    });

    test('a change of language reaches the running service', () async {
      await paired();
      await channels.start();
      await pumpEventQueue();
      final starts = background.starts;

      await channels.languageChanged();

      expect(background.starts, starts + 1);
    });

    test('a change of language starts no service on UnifiedPush', () async {
      await withEndpoint();

      await channels.languageChanged();

      expect(background.running, isFalse);
    });

    test('the distributor in use shows by its name', () async {
      distributor.inUse = 'io.heckel.ntfy';
      expect(await channels.distributorName(), 'io.heckel.ntfy');
      background.appNames['io.heckel.ntfy'] = 'ntfy';
      expect(await channels.distributorName(), 'ntfy');
      expect(await channels.hasDistributor(), isFalse);
      distributor.packages = ['io.heckel.ntfy'];
      expect(await channels.hasDistributor(), isTrue);
    });

    test('what the distributor delivers is handed over', () async {
      await withEndpoint();

      distributor.message(Uint8List.fromList([4, 5, 6]));
      await pumpEventQueue();

      expect(messages.single, [4, 5, 6]);
    });

    test('an endpoint the server refuses leaves the connection', () async {
      app.server.on(
        'PUT /api/device',
        (_) => json({
          'error': 'the endpoint must be a public HTTPS URL',
        }, status: 400),
      );
      await withEndpoint();

      expect(background.running, isTrue);
      expect(channels.channel.value, Channel.connection);
      expect(
        channels.distributorFailure.value,
        DistributorFailure.endpointRefused,
      );
      expect(await app.device.reception(), Reception.connection);
    });

    test(
      'a distributor that gives no endpoint leaves the connection',
      () async {
        distributor
          ..packages = ['io.heckel.ntfy']
          ..available = true;
        await paired();
        await channels.start();
        await pumpEventQueue();
        expect(background.running, isFalse);

        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(background.running, isTrue);
        expect(
          channels.distributorFailure.value,
          DistributorFailure.noEndpoint,
        );
      },
    );

    test('a refused registration says why, until one succeeds', () async {
      distributor
        ..packages = ['io.heckel.ntfy']
        ..available = true;
      await paired();
      await channels.start();
      await pumpEventQueue();

      distributor.lost(DistributorFailure.actionRequired);
      await pumpEventQueue();

      expect(channels.channel.value, Channel.connection);
      expect(
        channels.distributorFailure.value,
        DistributorFailure.actionRequired,
      );

      await channels.resumed();
      expect(distributor.registrations, 2, reason: 'asked again on return');
      expect(
        channels.distributorFailure.value,
        DistributorFailure.actionRequired,
        reason: 'kept until the distributor answers',
      );

      distributor.endpoint(endpoint);
      await pumpEventQueue();

      expect(channels.channel.value, Channel.unifiedpush);
      expect(channels.distributorFailure.value, isNull);
    });

    test('an endpoint kept from the last launch is used at once', () async {
      await withEndpoint();
      await channels.stop();
      final next = channelsFor(
        distributor: distributor,
        background: background,
      );
      addTearDown(next.stop);

      await next.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(next.channel.value, Channel.unifiedpush);
      expect(background.running, isFalse);
      expect(distributor.registrations, 2, reason: 'registered at each start');
    });

    test('a lost distributor hands over to the connection', () async {
      await withEndpoint();

      distributor.lost(DistributorFailure.unregistered);
      await pumpEventQueue();

      expect(background.running, isTrue);
      expect(registrations().last['channel'], 'connection');
      expect(registrations().last.containsKey('endpoint'), isFalse);
    });

    test('a distributor installed later replaces the connection', () async {
      await paired();
      await channels.start();
      await pumpEventQueue();
      expect(distributor.registrations, 0);

      distributor
        ..packages = ['io.heckel.ntfy']
        ..available = true;
      await channels.resumed();
      distributor.endpoint(endpoint);
      await pumpEventQueue();

      expect(distributor.registrations, 1);
      expect(background.running, isFalse);
    });

    test('removing the last key unregisters from the distributor', () async {
      await withEndpoint();
      app.server.on('DELETE /api/device/keys/$_alice', (_) => empty());

      await app.accounts.remove(_alice);
      await pumpEventQueue();

      expect(distributor.unregistrations, 1);
      expect(channels.channel.value, isNull);
      expect(await app.device.reception(), Reception.connection);
    });

    test(
      'while the app is closed, UnifiedPush only hands over and registers',
      () async {
        await paired();
        await channels.listen();

        distributor.message(Uint8List.fromList([7]));
        distributor.endpoint(endpoint);
        await pumpEventQueue();
        distributor.lost(DistributorFailure.unregistered);
        await pumpEventQueue();

        expect(messages.single, [7]);
        expect(registrations().single['endpoint'], endpoint);
        expect(background.starts, 0);
        expect(opened, isEmpty);
      },
    );
  });
}
