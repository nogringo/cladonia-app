import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

typedef WebSocketConnector = Future<WebSocket> Function(
  Uri url,
  Map<String, String> headers,
);

enum PushState { stopped, connecting, connected, waiting }

/// The websocket a device keeps open with the notification service
/// (docs/protocol.md, section 6): one encrypted payload per binary message.
/// It reconnects after a drop, sooner after a long connection.
class PushConnection {
  PushConnection({
    required this.url,
    required this.credential,
    required this.onMessage,
    this.onDropped,
    WebSocketConnector? connect,
  }) : _connect = connect ?? _connectWebSocket;

  final Uri url;
  final String credential;
  final void Function(Uint8List message) onMessage;

  /// Called when a connection could not open or went away, before the next
  /// attempt: the server closes the connection of a device it removed.
  final void Function()? onDropped;
  final WebSocketConnector _connect;

  final state = ValueNotifier(PushState.stopped);

  WebSocket? _socket;
  Timer? _retry;
  bool _running = false;
  int _failures = 0;

  /// Below the server's 90 seconds of silence, and enough to notice a socket
  /// that died while the computer slept.
  static const pingInterval = Duration(seconds: 45);
  static const maxDelay = Duration(minutes: 2);

  void start() {
    if (_running) return;
    _running = true;
    _open();
  }

  Future<void> stop() async {
    _running = false;
    _retry?.cancel();
    state.value = PushState.stopped;
    final socket = _socket;
    _socket = null;
    // Without a network, the server's answer to the close never comes.
    await socket?.close().timeout(
      const Duration(seconds: 2),
      onTimeout: () => null,
    );
  }

  /// Opens a new connection at once, such as after the computer slept: the
  /// old one is likely dead, and the ping would take up to a minute to tell.
  void reconnect() {
    if (!_running || state.value == PushState.connecting) return;
    _retry?.cancel();
    _failures = 0;
    final socket = _socket;
    _socket = null;
    unawaited(
      socket?.close().timeout(
        const Duration(seconds: 2),
        onTimeout: () => null,
      ),
    );
    _open();
  }

  Future<void> _open() async {
    state.value = PushState.connecting;
    final WebSocket socket;
    try {
      socket = await _connect(url, {'authorization': 'Bearer $credential'});
    } on Exception {
      _dropped(null);
      return;
    }
    if (!_running) {
      await socket.close();
      return;
    }
    _socket = socket..pingInterval = pingInterval;
    _failures = 0;
    state.value = PushState.connected;
    socket.listen(
      (data) {
        if (data is List<int>) onMessage(Uint8List.fromList(data));
      },
      onDone: () => _dropped(socket),
      onError: (_) => _dropped(socket),
      cancelOnError: true,
    );
  }

  void _dropped(WebSocket? socket) {
    if (socket != null && socket != _socket) return;
    _socket = null;
    if (!_running) return;
    onDropped?.call();
    final seconds = min(1 << min(_failures, 16), maxDelay.inSeconds);
    _failures++;
    state.value = PushState.waiting;
    _retry = Timer(Duration(seconds: seconds), _open);
  }
}

Future<WebSocket> _connectWebSocket(Uri url, Map<String, String> headers) =>
    WebSocket.connect(
      url.toString(),
      headers: headers,
    ).timeout(const Duration(seconds: 15));
