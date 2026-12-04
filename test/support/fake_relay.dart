import 'dart:convert';
import 'dart:io';

import 'package:dostr_core/dostr_core.dart';

/// A relay on a local port: it answers each `REQ` with the [events] that
/// match its `kinds` and `authors`, then `EOSE`. A silent one accepts the
/// `REQ` and never answers, as some indexers do. It keeps each `EVENT`, and
/// with [auth], only from a connection that authenticated (NIP-42).
class FakeRelay {
  FakeRelay._(this._server);

  static Future<FakeRelay> start(
    List<Nip01Event> events, {
    bool silent = false,
    bool auth = false,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final relay = FakeRelay._(server);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      const challenge = 'challenge';
      String? authenticated;
      if (auth) socket.add(jsonEncode(['AUTH', challenge]));
      socket.listen((data) {
        if (data is! String) return;
        final message = jsonDecode(data);
        if (message is! List) return;
        if (message case ['AUTH', Map<String, Object?> json]) {
          final event = Nip01Event.fromJson(json);
          final answers =
              event.kind == 22242 &&
              event.tags.any((tag) => tag.length > 1 && tag[1] == challenge);
          if (answers) authenticated = event.pubkey;
          socket.add(jsonEncode(['OK', event.id, answers, '']));
          return;
        }
        if (message case ['EVENT', Map<String, Object?> json]) {
          final event = Nip01Event.fromJson(json);
          if (auth && authenticated == null) {
            socket.add(
              jsonEncode(['OK', event.id, false, 'auth-required: who are you']),
            );
            return;
          }
          relay.published.add(event);
          relay.pathOf[event.id] = request.uri.path;
          socket.add(jsonEncode(['OK', event.id, true, '']));
          return;
        }
        if (message.first != 'REQ') return;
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
  final published = <Nip01Event>[];

  /// The path each published event was written on, by id.
  final pathOf = <String, String>{};

  String get url => 'ws://127.0.0.1:${_server.port}';

  Future<void> close() => _server.close(force: true);
}

bool _matches(Map<String, Object?> filter, Nip01Event event) {
  final kinds = filter['kinds'];
  final authors = filter['authors'];
  return (kinds is! List || kinds.contains(event.kind)) &&
      (authors is! List || authors.contains(event.pubkey));
}
