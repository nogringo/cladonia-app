import 'dart:convert';

import 'package:cladonia/device/device_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Answers the requests the app sends, and records them.
class FakeServer {
  final requests = <http.Request>[];
  final _routes = <String, http.Response Function(http.Request)>{};

  /// [route] is `METHOD /path`, the path without its query.
  void on(String route, http.Response Function(http.Request request) answer) {
    _routes[route] = answer;
  }

  bool handles(String route) => _routes.containsKey(route);

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    final answer = _routes['${request.method} ${request.url.path}'];
    return answer?.call(request) ?? json({'error': 'not found'}, status: 404);
  });

  Map<String, Object?> bodyOf(http.Request request) =>
      jsonDecode(request.body) as Map<String, Object?>;
}

http.Response json(Object? body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response empty([int status = 204]) => http.Response('', status);

class MemorySecretStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
