import 'dart:async';
import 'dart:io';

import 'package:cladonia/delivery/push_connection.dart';
import 'package:flutter_test/flutter_test.dart';

/// A notification service on localhost: it records the Authorization header
/// of each connection and hands the sockets to the test.
class LocalService {
  late final HttpServer _server;
  final sockets = StreamController<WebSocket>();
  final authorizations = <String?>[];

  Uri get url => Uri.parse('ws://127.0.0.1:${_server.port}');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      authorizations.add(request.headers.value('authorization'));
      sockets.add(await WebSocketTransformer.upgrade(request));
    });
  }

  Future<void> close() => _server.close(force: true);
}

void main() {
  late LocalService service;
  late StreamIterator<WebSocket> sockets;

  setUp(() async {
    service = LocalService();
    await service.start();
    sockets = StreamIterator(service.sockets.stream);
  });

  tearDown(() => service.close());

  Future<WebSocket> nextSocket() async {
    expect(await sockets.moveNext().timeout(const Duration(seconds: 5)), true);
    return sockets.current;
  }

  test('it authenticates and delivers each binary message', () async {
    final messages = StreamController<List<int>>();
    final connection = PushConnection(
      url: service.url,
      credential: 'secret',
      onMessage: messages.add,
    )..start();
    addTearDown(connection.stop);

    final socket = await nextSocket();
    socket.add([1, 2, 3]);
    socket.add('a text frame is ignored');
    socket.add([4]);

    expect(await messages.stream.take(2).toList(), [
      [1, 2, 3],
      [4],
    ]);
    expect(service.authorizations.single, 'Bearer secret');
    expect(connection.state.value, PushState.connected);
  });

  test('after a sleep, it connects again at once, without a drop', () async {
    var dropped = 0;
    final connection = PushConnection(
      url: service.url,
      credential: 'secret',
      onMessage: (_) {},
      onDropped: () => dropped++,
    )..start();
    addTearDown(connection.stop);
    final first = await nextSocket();
    await pumpEventQueue();
    expect(connection.state.value, PushState.connected);

    connection.reconnect();
    final second = await nextSocket();
    final firstClosed = first.toList();

    await expectLater(firstClosed, completes);
    await pumpEventQueue();
    expect(second.closeCode, isNull);
    expect(connection.state.value, PushState.connected);
    expect(dropped, 0, reason: 'nothing to ask the server');
  });

  test('a dropped connection reports it and comes back', () async {
    var dropped = 0;
    final connection = PushConnection(
      url: service.url,
      credential: 'secret',
      onMessage: (_) {},
      onDropped: () => dropped++,
    )..start();
    addTearDown(connection.stop);

    final first = await nextSocket();
    await first.close();
    final second = await nextSocket();

    expect(dropped, 1);
    expect(second.readyState, WebSocket.open);
    expect(service.authorizations, hasLength(2));
  });

  test('a refused connection is tried again later', () async {
    var attempts = 0;
    final drops = StreamController<void>();
    final connection = PushConnection(
      url: service.url,
      credential: 'secret',
      onMessage: (_) {},
      onDropped: () => drops.add(null),
      connect: (url, headers) async {
        attempts++;
        throw const SocketException('refused');
      },
    )..start();
    addTearDown(connection.stop);

    await drops.stream.first;
    expect(connection.state.value, PushState.waiting);
    expect(attempts, 1);
  });

  test('stop closes the connection for good', () async {
    final connection = PushConnection(
      url: service.url,
      credential: 'secret',
      onMessage: (_) {},
    )..start();
    final socket = await nextSocket();
    final closed = socket.toList();

    await connection.stop();
    await closed;

    expect(connection.state.value, PushState.stopped);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(service.authorizations, hasLength(1));
  });
}
