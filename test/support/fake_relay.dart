import 'dart:convert';
import 'dart:io';

import 'package:dostr_core/dostr_core.dart';

/// A relay on a local port: it answers each `REQ` with the [events] that
/// match its `kinds` and `authors`, then `EOSE`. A silent one accepts the
/// `REQ` and never answers, as some indexers do.
class FakeRelay {
  FakeRelay._(this._server);

  static Future<FakeRelay> start(
    List<Nip01Event> events, {
    bool silent = false,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final relay = FakeRelay._(server);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((data) {
        if (data is! String) return;
        final message = jsonDecode(data);
        if (message is! List || message.first != 'REQ') return;
        relay.requests++;
        if (silent) return;
        final id = message[1];
        final filters = message.skip(2).whereType<Map<String, Object?>>();
        for (final event in events) {
          if (filters.any((filter) => _matches(filter, event))) {
            socket.add(jsonEncode(['EVENT', id, event.toJson()]));
          }
        }
        socket.add(jsonEncode(['EOSE', id]));
      });
    });
    return relay;
  }

  final HttpServer _server;
  int requests = 0;

  String get url => 'ws://127.0.0.1:${_server.port}';

  Future<void> close() => _server.close(force: true);
}

bool _matches(Map<String, Object?> filter, Nip01Event event) {
  final kinds = filter['kinds'];
  final authors = filter['authors'];
  return (kinds is! List || kinds.contains(event.kind)) &&
      (authors is! List || authors.contains(event.pubkey));
}
